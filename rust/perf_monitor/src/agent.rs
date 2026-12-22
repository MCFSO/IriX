//! 运行中 JVM 内存类字节码提取（JVMTI 临时代理）。
//!
//! 隐藏类（`defineHiddenClass` / LambdaMetafactory 生成的 `xxx/0x...`）以及由自定义
//! 类加载器在内存中定义、磁盘上没有 `.class` 文件的类无法通过 classpath / jar 定位。
//! 这里通过 JDK 诊断命令 `JVMTI.agent_load` 把本动态库临时作为原生 JVMTI 代理加载到
//! 目标 JVM，读取已加载类的元数据、常量池与方法字节码，重建为完整的 class 文件字节。
//!
//! - 代理只导出 `Agent_OnAttach`，不注册任何 JVMTI 事件、不启动线程、不修改类定义；
//! - 只在磁盘定位失败且实例仍在运行时按需触发；
//! - `read_bytecode` 结果标记 `originKind = "jvmtiMemory"`。

use crate::{jdk, process, ApiError, ApiResult};
use std::collections::HashMap;
use std::ffi::{c_char, c_int, c_void, CStr};
use std::fs;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

pub(crate) struct CapturedClass {
    pub bytes: Vec<u8>,
    pub origin: String,
}

fn display_class_name(internal_name: &str) -> String {
    if let Some(index) = internal_name.find("/0x") {
        format!(
            "{}/{}",
            internal_name[..index].replace('/', "."),
            &internal_name[index + 1..]
        )
    } else {
        internal_name.replace('/', ".")
    }
}

fn status_path_for(out_path: &Path) -> PathBuf {
    let mut name = out_path
        .file_name()
        .map(|name| name.to_string_lossy().into_owned())
        .unwrap_or_else(|| "xmc-perf-loaded".to_string());
    name.push_str(".status");
    out_path.with_file_name(name)
}

fn hex_encode(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len() * 2);
    for byte in bytes {
        out.push_str(&format!("{byte:02x}"));
    }
    out
}

fn hex_decode(text: &str) -> Option<Vec<u8>> {
    if text.len() % 2 != 0 {
        return None;
    }
    let bytes = text.as_bytes();
    let mut out = Vec::with_capacity(bytes.len() / 2);
    let mut i = 0usize;
    while i + 1 < bytes.len() {
        let hi = (bytes[i] as char).to_digit(16)?;
        let lo = (bytes[i + 1] as char).to_digit(16)?;
        out.push(((hi << 4) | lo) as u8);
        i += 2;
    }
    Some(out)
}

/// 目标 JVM 要求去除的类签名（`Lpkg/Foo;` → `pkg/Foo`）。
fn signature_to_internal(signature: &str) -> String {
    let trimmed = signature.trim();
    let raw = trimmed.strip_prefix('L').unwrap_or(trimmed);
    let raw = raw.strip_suffix(';').unwrap_or(raw);
    // JVMTI 对隐藏类返回签名形如 `LFoo.0x0000...;`（JVM 内部类名实际为 `Foo/0x...`）。
    raw.replace(".0x", "/0x")
}

fn current_library_path() -> Option<PathBuf> {
    #[cfg(windows)]
    {
        use std::ffi::OsString;
        use std::os::windows::ffi::OsStringExt;
        use windows_sys::Win32::System::LibraryLoader::{
            GetModuleFileNameW, GetModuleHandleExW, GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS,
            GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
        };
        unsafe {
            let mut module = std::ptr::null_mut();
            let address = current_library_path as *const () as *const u16;
            let ok = GetModuleHandleExW(
                GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS
                    | GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                address,
                &mut module,
            );
            if ok == 0 || module.is_null() {
                return None;
            }
            let mut buffer = vec![0u16; 32768];
            let len = GetModuleFileNameW(module, buffer.as_mut_ptr(), buffer.len() as u32);
            if len == 0 || len as usize >= buffer.len() {
                return None;
            }
            Some(PathBuf::from(OsString::from_wide(&buffer[..len as usize])))
        }
    }
    #[cfg(unix)]
    {
        #[repr(C)]
        struct DlInfo {
            dli_fname: *const c_char,
            dli_fbase: *mut c_void,
            dli_sname: *const c_char,
            dli_saddr: *mut c_void,
        }
        extern "C" {
            fn dladdr(addr: *const c_void, info: *mut DlInfo) -> c_int;
        }
        unsafe {
            let mut info = DlInfo {
                dli_fname: std::ptr::null(),
                dli_fbase: std::ptr::null_mut(),
                dli_sname: std::ptr::null(),
                dli_saddr: std::ptr::null_mut(),
            };
            let address = current_library_path as *const () as *const c_void;
            if dladdr(address, &mut info) == 0 || info.dli_fname.is_null() {
                return None;
            }
            let text = CStr::from_ptr(info.dli_fname).to_string_lossy().into_owned();
            if text.is_empty() {
                None
            } else {
                Some(PathBuf::from(text))
            }
        }
    }
    #[cfg(not(any(windows, unix)))]
    {
        None
    }
}

/// 在主进程（Rust）中调用：把本 DLL 作为 JVMTI 代理临时加载到目标 JVM，
/// 提取 `internal_name` 对应的已加载类字节码。返回 `Ok(None)` 表示 JVM 中
/// 没有匹配的已加载类。
pub(crate) fn capture_loaded_class(
    pid: u32,
    runtime_hint: Option<&str>,
    internal_name: &str,
    method_name: Option<&str>,
) -> ApiResult<Option<CapturedClass>> {
    let resolved = process::resolve_jvm_pid(pid);
    let tools = jdk::locate_tools(resolved, runtime_hint)?;
    let library = current_library_path().ok_or_else(|| {
        ApiError::new(
            "hidden_class_unavailable",
            "无法确定性能监测器动态库路径，不能加载 JVMTI 字节码提取代理",
        )
    })?;
    let stamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|duration| duration.as_nanos())
        .unwrap_or(0);
    let out_path = std::env::temp_dir().join(format!(
        "xmc-perf-loaded-{resolved}-{stamp}.class"
    ));
    let status_path = status_path_for(&out_path);
    let _ = fs::remove_file(&out_path);
    let _ = fs::remove_file(&status_path);

    let options = format!(
        "{}.{}.{}",
        hex_encode(internal_name.as_bytes()),
        hex_encode(out_path.to_string_lossy().as_bytes()),
        hex_encode(method_name.unwrap_or("").as_bytes())
    );
    let library_text = library.to_string_lossy().into_owned();
    let library_arg = if library_text.chars().any(char::is_whitespace) {
        // jcmd 会把参数重新拼成一条诊断命令字符串，含空格的路径需要保留内层引号。
        format!("\"{}\"", library_text.replace('"', "\\\""))
    } else {
        library_text
    };
    let output = jdk::run_tool(
        &tools.jcmd,
        &[
            resolved.to_string(),
            "JVMTI.agent_load".to_string(),
            library_arg,
            options,
        ],
        Duration::from_secs(20),
    )?;

    let status = fs::read_to_string(&status_path).unwrap_or_default();
    let _ = fs::remove_file(&status_path);

    if status.starts_with("ok") {
        let bytes = fs::read(&out_path).map_err(|e| {
            ApiError::new(
                "hidden_class_unavailable",
                format!("JVMTI 代理已提取字节码但无法读取输出文件：{e}"),
            )
        })?;
        let _ = fs::remove_file(&out_path);
        if bytes.is_empty() {
            return Err(ApiError::new(
                "hidden_class_unavailable",
                "JVMTI 代理返回了空的 class 字节码",
            ));
        }
        return Ok(Some(CapturedClass {
            bytes,
            origin: format!("JVMTI 运行中 JVM 内存（{}）", display_class_name(internal_name)),
        }));
    }
    let _ = fs::remove_file(&out_path);
    if status.starts_with("not_found") {
        return Ok(None);
    }
    if let Some(detail) = status.strip_prefix("error:") {
        return Err(ApiError::new(
            "hidden_class_unavailable",
            format!(
                "无法从运行中的 JVM 提取 {} 的字节码：{}",
                display_class_name(internal_name),
                detail.trim()
            ),
        ));
    }
    let summary = output.error_summary();
    let combined = format!("{} {}", output.stdout.trim(), output.stderr.trim());
    let detail = if !summary.is_empty() {
        summary
    } else if !combined.trim().is_empty() {
        combined.trim().chars().take(320).collect::<String>()
    } else {
        "JVMTI.agent_load 未返回状态（目标 JDK 可能不支持该诊断命令）".to_string()
    };
    Err(ApiError::new(
        "hidden_class_unavailable",
        format!(
            "无法从运行中的 JVM 提取 {} 的字节码：{detail}",
            display_class_name(internal_name)
        ),
    ))
}

// ===== 目标 JVM 内的 JVMTI 代理实现 =====

type JvmtiEnv = *mut *const c_void;
type JniClass = *mut c_void;
type JniMethodId = *mut c_void;
type JniFieldId = *mut c_void;

const JVMTI_VERSION_1_2: c_int = 0x3001_0002;
const JVMTI_ERROR_NONE: c_int = 0;

#[repr(C)]
struct JvmtiCapabilities {
    words: [u32; 6],
}

/// 申请读取字节码 / 常量池 / 行号 / 局部变量表所需的 JVMTI 能力位。
/// 字段位序对应 jvmti.h 中 `jvmtiCapabilities`：
/// can_get_bytecodes(3)、can_get_synthetic_attribute(4)、can_get_source_file_name(11)、
/// can_get_line_numbers(12)、can_access_local_variables(14)、can_maintain_original_method_order(15)、
/// can_get_constant_pool(35)。
fn required_capabilities() -> JvmtiCapabilities {
    let word0 = (1u32 << 3)   // can_get_bytecodes
        | (1u32 << 4)         // can_get_synthetic_attribute
        | (1u32 << 11)        // can_get_source_file_name
        | (1u32 << 12);       // can_get_line_numbers
    let word1 = 1u32 << (35 - 32); // can_get_constant_pool
    JvmtiCapabilities {
        words: [word0, word1, 0, 0, 0, 0],
    }
}

#[repr(C)]
struct JvmtiLineNumberEntry {
    start_location: i64,
    line_number: i32,
}

#[repr(C)]
struct JvmtiLocalVariableEntry {
    start_location: i64,
    length: i32,
    name: *mut c_char,
    signature: *mut c_char,
    generic_signature: *mut c_char,
    slot: i32,
}

unsafe fn jvmti_fn<F>(env: JvmtiEnv, index: usize) -> F {
    let table = *env as *const usize;
    let slot = *table.add(index - 1);
    std::mem::transmute_copy::<usize, F>(&slot)
}

unsafe fn jvmti_deallocate(env: JvmtiEnv, ptr: *mut c_void) {
    if ptr.is_null() {
        return;
    }
    let f: unsafe extern "system" fn(JvmtiEnv, *mut c_void) -> c_int = jvmti_fn(env, 47);
    let _ = f(env, ptr);
}

unsafe fn take_jvmti_string(env: JvmtiEnv, ptr: *mut c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    let text = CStr::from_ptr(ptr).to_string_lossy().into_owned();
    jvmti_deallocate(env, ptr as *mut c_void);
    Some(text)
}

unsafe fn class_signature(env: JvmtiEnv, class: JniClass) -> Result<String, String> {
    let get: unsafe extern "system" fn(JvmtiEnv, JniClass, *mut *mut c_char, *mut *mut c_char) -> c_int =
        jvmti_fn(env, 48);
    let mut signature: *mut c_char = std::ptr::null_mut();
    let mut generic: *mut c_char = std::ptr::null_mut();
    let rc = get(env, class, &mut signature, &mut generic);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetClassSignature 失败（JVMTI 错误 {rc}）"));
    }
    let sig = take_jvmti_string(env, signature).unwrap_or_default();
    let _ = take_jvmti_string(env, generic);
    Ok(sig)
}

unsafe fn class_version(env: JvmtiEnv, class: JniClass) -> (u16, u16) {
    let get: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        *mut c_int,
        *mut c_int,
    ) -> c_int = jvmti_fn(env, 145);
    let mut minor = 0i32;
    let mut major = 0i32;
    let rc = get(env, class, &mut minor, &mut major);
    if rc == JVMTI_ERROR_NONE && major > 0 {
        (minor.clamp(0, u16::MAX as i32) as u16, major.clamp(0, u16::MAX as i32) as u16)
    } else {
        (0, 65)
    }
}

unsafe fn class_source_file(env: JvmtiEnv, class: JniClass) -> Option<String> {
    let get: unsafe extern "system" fn(JvmtiEnv, JniClass, *mut *mut c_char) -> c_int =
        jvmti_fn(env, 50);
    let mut name: *mut c_char = std::ptr::null_mut();
    if get(env, class, &mut name) != JVMTI_ERROR_NONE {
        return None;
    }
    take_jvmti_string(env, name).filter(|text| !text.is_empty())
}

unsafe fn class_modifiers(env: JvmtiEnv, class: JniClass) -> u16 {
    let get: unsafe extern "system" fn(JvmtiEnv, JniClass, *mut c_int) -> c_int = jvmti_fn(env, 51);
    let mut value = 0i32;
    if get(env, class, &mut value) == JVMTI_ERROR_NONE {
        value.clamp(0, u16::MAX as i32) as u16
    } else {
        0
    }
}

unsafe fn class_methods(env: JvmtiEnv, class: JniClass) -> Result<Vec<JniMethodId>, String> {
    let get: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        *mut c_int,
        *mut *mut JniMethodId,
    ) -> c_int = jvmti_fn(env, 52);
    let mut count = 0i32;
    let mut methods: *mut JniMethodId = std::ptr::null_mut();
    let rc = get(env, class, &mut count, &mut methods);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetClassMethods 失败（JVMTI 错误 {rc}）"));
    }
    let mut out = Vec::with_capacity(count.max(0) as usize);
    if !methods.is_null() {
        for index in 0..count.max(0) as usize {
            let method = *methods.add(index);
            out.push(method);
        }
        jvmti_deallocate(env, methods as *mut c_void);
    }
    Ok(out)
}

unsafe fn class_fields(env: JvmtiEnv, class: JniClass) -> Result<Vec<JniFieldId>, String> {
    let get: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        *mut c_int,
        *mut *mut JniFieldId,
    ) -> c_int = jvmti_fn(env, 53);
    let mut count = 0i32;
    let mut fields: *mut JniFieldId = std::ptr::null_mut();
    let rc = get(env, class, &mut count, &mut fields);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetClassFields 失败（JVMTI 错误 {rc}）"));
    }
    let mut out = Vec::with_capacity(count.max(0) as usize);
    if !fields.is_null() {
        for index in 0..count.max(0) as usize {
            out.push(*fields.add(index));
        }
        jvmti_deallocate(env, fields as *mut c_void);
    }
    Ok(out)
}

unsafe fn implemented_interfaces(env: JvmtiEnv, class: JniClass) -> Result<Vec<String>, String> {
    let get: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        *mut c_int,
        *mut *mut JniClass,
    ) -> c_int = jvmti_fn(env, 54);
    let mut count = 0i32;
    let mut classes: *mut JniClass = std::ptr::null_mut();
    let rc = get(env, class, &mut count, &mut classes);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetImplementedInterfaces 失败（JVMTI 错误 {rc}）"));
    }
    let mut out = Vec::with_capacity(count.max(0) as usize);
    if !classes.is_null() {
        for index in 0..count.max(0) as usize {
            let iface = *classes.add(index);
            if let Ok(signature) = class_signature(env, iface) {
                out.push(signature_to_internal(&signature));
            }
        }
        jvmti_deallocate(env, classes as *mut c_void);
    }
    Ok(out)
}

unsafe fn field_info(
    env: JvmtiEnv,
    class: JniClass,
    field: JniFieldId,
) -> Result<FieldData, String> {
    let get_name: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        JniFieldId,
        *mut *mut c_char,
        *mut *mut c_char,
        *mut *mut c_char,
    ) -> c_int = jvmti_fn(env, 60);
    let mut name: *mut c_char = std::ptr::null_mut();
    let mut signature: *mut c_char = std::ptr::null_mut();
    let mut generic: *mut c_char = std::ptr::null_mut();
    let rc = get_name(env, class, field, &mut name, &mut signature, &mut generic);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetFieldName 失败（JVMTI 错误 {rc}）"));
    }
    let name_text = take_jvmti_string(env, name).unwrap_or_default();
    let signature_text = take_jvmti_string(env, signature).unwrap_or_default();
    let _ = take_jvmti_string(env, generic);
    let get_modifiers: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        JniFieldId,
        *mut c_int,
    ) -> c_int = jvmti_fn(env, 62);
    let mut modifiers = 0i32;
    let _ = get_modifiers(env, class, field, &mut modifiers);
    Ok(FieldData {
        access: modifiers.clamp(0, u16::MAX as i32) as u16,
        name: name_text,
        descriptor: signature_text,
    })
}

#[derive(Debug, Clone)]
struct FieldData {
    access: u16,
    name: String,
    descriptor: String,
}

#[derive(Debug, Clone)]
struct LocalVarData {
    start_pc: u16,
    length: u16,
    name: String,
    descriptor: String,
    slot: u16,
}

#[derive(Debug, Clone)]
struct CodeData {
    bytecodes: Vec<u8>,
    max_locals: u16,
    lines: Vec<(u16, u16)>,
    locals: Vec<LocalVarData>,
}

#[derive(Debug, Clone)]
struct MethodData {
    access: u16,
    name: String,
    descriptor: String,
    code: Option<CodeData>,
}

unsafe fn method_info(env: JvmtiEnv, method: JniMethodId) -> Result<MethodData, String> {
    let get_name: unsafe extern "system" fn(
        JvmtiEnv,
        JniMethodId,
        *mut *mut c_char,
        *mut *mut c_char,
        *mut *mut c_char,
    ) -> c_int = jvmti_fn(env, 64);
    let mut name: *mut c_char = std::ptr::null_mut();
    let mut signature: *mut c_char = std::ptr::null_mut();
    let mut generic: *mut c_char = std::ptr::null_mut();
    let rc = get_name(env, method, &mut name, &mut signature, &mut generic);
    if rc != JVMTI_ERROR_NONE {
        return Err(format!("GetMethodName 失败（JVMTI 错误 {rc}）"));
    }
    let name_text = take_jvmti_string(env, name).unwrap_or_default();
    let signature_text = take_jvmti_string(env, signature).unwrap_or_default();
    let _ = take_jvmti_string(env, generic);

    let get_modifiers: unsafe extern "system" fn(
        JvmtiEnv,
        JniMethodId,
        *mut c_int,
    ) -> c_int = jvmti_fn(env, 66);
    let mut modifiers = 0i32;
    if get_modifiers(env, method, &mut modifiers) != JVMTI_ERROR_NONE {
        modifiers = 0;
    }
    let mut access = modifiers.clamp(0, u16::MAX as i32) as u16;

    let is_native: unsafe extern "system" fn(JvmtiEnv, JniMethodId, *mut u8) -> c_int =
        jvmti_fn(env, 76);
    let is_synthetic: unsafe extern "system" fn(JvmtiEnv, JniMethodId, *mut u8) -> c_int =
        jvmti_fn(env, 77);
    let mut native = 0u8;
    let mut synthetic = 0u8;
    let _ = is_native(env, method, &mut native);
    let _ = is_synthetic(env, method, &mut synthetic);
    if synthetic != 0 {
        access |= 0x1000;
    }
    let is_abstract = access & 0x0400 != 0;

    let code = if native != 0 || is_abstract {
        None
    } else {
        let get_bytecodes: unsafe extern "system" fn(
            JvmtiEnv,
            JniMethodId,
            *mut c_int,
            *mut *mut u8,
        ) -> c_int = jvmti_fn(env, 75);
        let mut bytecode_count = 0i32;
        let mut bytecodes: *mut u8 = std::ptr::null_mut();
        let rc = get_bytecodes(env, method, &mut bytecode_count, &mut bytecodes);
        if rc != JVMTI_ERROR_NONE {
            return Err(format!(
                "GetBytecodes({name_text}) 失败（JVMTI 错误 {rc}）"
            ));
        }
        let mut bytes = Vec::new();
        if !bytecodes.is_null() && bytecode_count > 0 {
            bytes.extend_from_slice(std::slice::from_raw_parts(
                bytecodes,
                bytecode_count as usize,
            ));
            jvmti_deallocate(env, bytecodes as *mut c_void);
        }
        if bytes.len() > u16::MAX as usize {
            return Err(format!("方法 {name_text} 的字节码超过 65535 字节"));
        }

        let get_max_locals: unsafe extern "system" fn(
            JvmtiEnv,
            JniMethodId,
            *mut c_int,
        ) -> c_int = jvmti_fn(env, 68);
        let mut max_locals = 0i32;
        let _ = get_max_locals(env, method, &mut max_locals);

        let get_lines: unsafe extern "system" fn(
            JvmtiEnv,
            JniMethodId,
            *mut c_int,
            *mut *mut JvmtiLineNumberEntry,
        ) -> c_int = jvmti_fn(env, 70);
        let mut line_count = 0i32;
        let mut lines_ptr: *mut JvmtiLineNumberEntry = std::ptr::null_mut();
        let mut lines = Vec::new();
        if get_lines(env, method, &mut line_count, &mut lines_ptr) == JVMTI_ERROR_NONE
            && !lines_ptr.is_null()
        {
            for index in 0..line_count.max(0) as usize {
                let entry = &*lines_ptr.add(index);
                if entry.start_location >= 0 && entry.start_location <= u16::MAX as i64 {
                    lines.push((
                        entry.start_location as u16,
                        entry.line_number.clamp(0, u16::MAX as i32) as u16,
                    ));
                }
            }
            jvmti_deallocate(env, lines_ptr as *mut c_void);
        }
        lines.sort_by_key(|entry| entry.0);

        let get_locals: unsafe extern "system" fn(
            JvmtiEnv,
            JniMethodId,
            *mut c_int,
            *mut *mut JvmtiLocalVariableEntry,
        ) -> c_int = jvmti_fn(env, 72);
        let mut local_count = 0i32;
        let mut locals_ptr: *mut JvmtiLocalVariableEntry = std::ptr::null_mut();
        let mut locals = Vec::new();
        if get_locals(env, method, &mut local_count, &mut locals_ptr) == JVMTI_ERROR_NONE
            && !locals_ptr.is_null()
        {
            for index in 0..local_count.max(0) as usize {
                let entry = &*locals_ptr.add(index);
                let local_name = take_jvmti_string(env, entry.name).unwrap_or_default();
                let local_desc = take_jvmti_string(env, entry.signature).unwrap_or_default();
                let _ = take_jvmti_string(env, entry.generic_signature);
                if entry.start_location >= 0
                    && entry.length >= 0
                    && entry.slot >= 0
                    && entry.start_location <= u16::MAX as i64
                    && entry.length <= u16::MAX as i32
                    && entry.slot <= u16::MAX as i32
                {
                    locals.push(LocalVarData {
                        start_pc: entry.start_location as u16,
                        length: entry.length as u16,
                        name: local_name,
                        descriptor: local_desc,
                        slot: entry.slot as u16,
                    });
                }
            }
            jvmti_deallocate(env, locals_ptr as *mut c_void);
        }

        Some(CodeData {
            bytecodes: bytes,
            max_locals: max_locals.clamp(0, u16::MAX as i32) as u16,
            lines,
            locals,
        })
    };

    Ok(MethodData {
        access,
        name: name_text,
        descriptor: signature_text,
        code,
    })
}

fn has_method_named(methods: &[(String, String)], name: &str) -> bool {
    methods.iter().any(|(method_name, _)| method_name == name)
}

unsafe fn method_names(env: JvmtiEnv, class: JniClass) -> Result<Vec<(String, String)>, String> {
    let methods = class_methods(env, class)?;
    let mut names = Vec::with_capacity(methods.len());
    for method in methods {
        let get_name: unsafe extern "system" fn(
            JvmtiEnv,
            JniMethodId,
            *mut *mut c_char,
            *mut *mut c_char,
            *mut *mut c_char,
        ) -> c_int = jvmti_fn(env, 64);
        let mut name: *mut c_char = std::ptr::null_mut();
        let mut sig: *mut c_char = std::ptr::null_mut();
        let mut generic: *mut c_char = std::ptr::null_mut();
        if get_name(env, method, &mut name, &mut sig, &mut generic) == JVMTI_ERROR_NONE {
            let name_text = take_jvmti_string(env, name).unwrap_or_default();
            let sig_text = take_jvmti_string(env, sig).unwrap_or_default();
            let _ = take_jvmti_string(env, generic);
            names.push((name_text, sig_text));
        }
    }
    Ok(names)
}

enum Selection {
    Found(JniClass),
    NotFound,
    Error(String),
}

unsafe fn select_class(
    env: JvmtiEnv,
    target_internal: &str,
    method_name: Option<&str>,
) -> Selection {
    let get_loaded: unsafe extern "system" fn(
        JvmtiEnv,
        *mut c_int,
        *mut *mut JniClass,
    ) -> c_int = jvmti_fn(env, 78);
    let mut count = 0i32;
    let mut classes: *mut JniClass = std::ptr::null_mut();
    let rc = get_loaded(env, &mut count, &mut classes);
    if rc != JVMTI_ERROR_NONE {
        return Selection::Error(format!("GetLoadedClasses 失败（JVMTI 错误 {rc}）"));
    }
    if classes.is_null() {
        return Selection::NotFound;
    }
    let mut exact: Option<JniClass> = None;
    let mut prefixed: Vec<(JniClass, String)> = Vec::new();
    let prefix = format!("{target_internal}/0x");
    for index in 0..count.max(0) as usize {
        let class = *classes.add(index);
        let Ok(signature) = class_signature(env, class) else {
            continue;
        };
        let internal = signature_to_internal(&signature);
        if internal == target_internal {
            exact = Some(class);
            break;
        }
        if internal.starts_with(&prefix) {
            prefixed.push((class, internal));
        }
    }
    jvmti_deallocate(env, classes as *mut c_void);
    if let Some(class) = exact {
        return Selection::Found(class);
    }
    if prefixed.is_empty() {
        return Selection::NotFound;
    }
    if prefixed.len() == 1 {
        return Selection::Found(prefixed[0].0);
    }
    if let Some(method) = method_name {
        let mut matches = Vec::new();
        for (class, _name) in &prefixed {
            if let Ok(methods) = method_names(env, *class) {
                if has_method_named(&methods, method) {
                    matches.push(*class);
                }
            }
        }
        if matches.len() == 1 {
            return Selection::Found(matches[0]);
        }
    }
    let names: Vec<String> = prefixed.iter().map(|(_, name)| name.clone()).collect();
    Selection::Error(format!(
        "找到多个同名隐藏类，请提供带 /0x 后缀的完整类名或指定方法名：{}",
        names.join(", ")
    ))
}

// ===== 常量池编辑 =====

#[derive(Debug, Clone)]
enum CpKind {
    Utf8(String),
    Class(u16),
    Other,
}

#[derive(Debug, Clone)]
#[allow(dead_code)]
struct CpEditor {
    count: u16,
    bytes: Vec<u8>,
    entries: Vec<(u16, CpKind)>,
    utf8_map: HashMap<String, u16>,
    class_map: HashMap<String, u16>,
}

fn read_u2_at(bytes: &[u8], pos: &mut usize) -> Result<u16, String> {
    let hi = *bytes.get(*pos).ok_or_else(|| "常量池越界".to_string())? as u16;
    let lo = *bytes
        .get(*pos + 1)
        .ok_or_else(|| "常量池越界".to_string())? as u16;
    *pos += 2;
    Ok((hi << 8) | lo)
}

impl CpEditor {
    fn parse(count: u16, bytes: Vec<u8>) -> Result<Self, String> {
        let mut entries = Vec::new();
        let mut pos = 0usize;
        let mut index = 1u16;
        while index < count {
            let tag = *bytes.get(pos).ok_or_else(|| "常量池数据提前结束".to_string())?;
            pos += 1;
            match tag {
                1 => {
                    let len = read_u2_at(&bytes, &mut pos)? as usize;
                    let end = pos + len;
                    if end > bytes.len() {
                        return Err("常量池 Utf8 越界".to_string());
                    }
                    let text = String::from_utf8_lossy(&bytes[pos..end]).into_owned();
                    pos = end;
                    entries.push((index, CpKind::Utf8(text)));
                }
                3 | 4 => {
                    pos += 4;
                    entries.push((index, CpKind::Other));
                }
                5 | 6 => {
                    pos += 8;
                    entries.push((index, CpKind::Other));
                    index += 1; // 占两个槽位
                    if pos > bytes.len() {
                        return Err("常量池 Long/Double 越界".to_string());
                    }
                }
                7 => {
                    let name_idx = read_u2_at(&bytes, &mut pos)?;
                    entries.push((index, CpKind::Class(name_idx)));
                }
                8 | 16 | 19 | 20 => {
                    pos += 2;
                    entries.push((index, CpKind::Other));
                }
                15 => {
                    pos += 3;
                    entries.push((index, CpKind::Other));
                }
                9 | 10 | 11 | 12 | 17 | 18 => {
                    pos += 4;
                    entries.push((index, CpKind::Other));
                }
                other => {
                    return Err(format!("常量池中出现未知标签 {other}"));
                }
            }
            if pos > bytes.len() {
                return Err("常量池数据越界".to_string());
            }
            index += 1;
        }
        let mut utf8_map = HashMap::new();
        for (idx, kind) in &entries {
            if let CpKind::Utf8(text) = kind {
                utf8_map.entry(text.clone()).or_insert(*idx);
            }
        }
        let mut class_map = HashMap::new();
        for (idx, kind) in &entries {
            if let CpKind::Class(name_idx) = kind {
                if let Some((_, CpKind::Utf8(name))) = entries
                    .iter()
                    .find(|(entry_idx, _)| entry_idx == name_idx)
                {
                    class_map.entry(name.clone()).or_insert(*idx);
                }
            }
        }
        Ok(Self {
            count,
            bytes,
            entries,
            utf8_map,
            class_map,
        })
    }

    fn ensure_utf8(&mut self, text: &str) -> Result<u16, String> {
        if let Some(index) = self.utf8_map.get(text) {
            return Ok(*index);
        }
        let bytes = text.as_bytes();
        if bytes.len() > u16::MAX as usize {
            return Err("Utf8 常量过长".to_string());
        }
        let index = self.count;
        if index == u16::MAX {
            return Err("常量池已满".to_string());
        }
        self.bytes.push(1);
        self.bytes.extend_from_slice(&(bytes.len() as u16).to_be_bytes());
        self.bytes.extend_from_slice(bytes);
        self.count += 1;
        self.entries.push((index, CpKind::Utf8(text.to_string())));
        self.utf8_map.insert(text.to_string(), index);
        Ok(index)
    }

    fn ensure_class(&mut self, internal_name: &str) -> Result<u16, String> {
        if let Some(index) = self.class_map.get(internal_name) {
            return Ok(*index);
        }
        let name_index = self.ensure_utf8(internal_name)?;
        let index = self.count;
        if index == u16::MAX {
            return Err("常量池已满".to_string());
        }
        self.bytes.push(7);
        self.bytes.extend_from_slice(&name_index.to_be_bytes());
        self.count += 1;
        self.entries.push((index, CpKind::Class(name_index)));
        self.class_map.insert(internal_name.to_string(), index);
        Ok(index)
    }
}

fn write_u2(out: &mut Vec<u8>, value: u16) {
    out.extend_from_slice(&value.to_be_bytes());
}
fn write_u4(out: &mut Vec<u8>, value: u32) {
    out.extend_from_slice(&value.to_be_bytes());
}

struct PreparedField {
    access: u16,
    name_idx: u16,
    descriptor_idx: u16,
}

struct PreparedLocal {
    start_pc: u16,
    length: u16,
    name_idx: u16,
    descriptor_idx: u16,
    slot: u16,
}

struct PreparedMethod {
    access: u16,
    name_idx: u16,
    descriptor_idx: u16,
    code: Option<PreparedCode>,
}

struct PreparedCode {
    max_locals: u16,
    bytecodes: Vec<u8>,
    lines: Vec<(u16, u16)>,
    locals: Vec<PreparedLocal>,
}

fn build_class_file(
    cp: &mut CpEditor,
    minor: u16,
    major: u16,
    access: u16,
    class_internal: &str,
    interfaces: &[String],
    fields: &[FieldData],
    methods: &[MethodData],
    source_file: Option<&str>,
) -> Result<Vec<u8>, String> {
    let this_idx = cp.ensure_class(class_internal)?;
    let super_idx = cp.ensure_class("java/lang/Object")?;
    let mut interface_idxs = Vec::with_capacity(interfaces.len());
    for interface in interfaces {
        interface_idxs.push(cp.ensure_class(interface)?);
    }
    let mut prepared_fields = Vec::with_capacity(fields.len());
    for field in fields {
        prepared_fields.push(PreparedField {
            access: field.access,
            name_idx: cp.ensure_utf8(&field.name)?,
            descriptor_idx: cp.ensure_utf8(&field.descriptor)?,
        });
    }
    let code_attr_idx = cp.ensure_utf8("Code")?;
    let line_attr_idx = cp.ensure_utf8("LineNumberTable")?;
    let local_attr_idx = cp.ensure_utf8("LocalVariableTable")?;
    let source_attr_name_idx = if source_file.is_some() {
        Some(cp.ensure_utf8("SourceFile")?)
    } else {
        None
    };
    let mut source_idx = None;
    if let Some(source) = source_file {
        source_idx = Some(cp.ensure_utf8(source)?);
    }
    let mut prepared_methods = Vec::with_capacity(methods.len());
    for method in methods {
        let mut prepared_code = None;
        if let Some(code) = &method.code {
            let mut locals = Vec::with_capacity(code.locals.len());
            for local in &code.locals {
                locals.push(PreparedLocal {
                    start_pc: local.start_pc,
                    length: local.length,
                    name_idx: cp.ensure_utf8(&local.name)?,
                    descriptor_idx: cp.ensure_utf8(&local.descriptor)?,
                    slot: local.slot,
                });
            }
            prepared_code = Some(PreparedCode {
                max_locals: code.max_locals,
                bytecodes: code.bytecodes.clone(),
                lines: code.lines.clone(),
                locals,
            });
        }
        prepared_methods.push(PreparedMethod {
            access: method.access,
            name_idx: cp.ensure_utf8(&method.name)?,
            descriptor_idx: cp.ensure_utf8(&method.descriptor)?,
            code: prepared_code,
        });
    }

    let mut out = Vec::new();
    write_u4(&mut out, 0xCAFE_BABE);
    write_u2(&mut out, minor);
    write_u2(&mut out, major);
    write_u2(&mut out, cp.count);
    out.extend_from_slice(&cp.bytes);
    write_u2(&mut out, access);
    write_u2(&mut out, this_idx);
    write_u2(&mut out, super_idx);
    write_u2(&mut out, interface_idxs.len() as u16);
    for idx in &interface_idxs {
        write_u2(&mut out, *idx);
    }
    write_u2(&mut out, prepared_fields.len() as u16);
    for field in &prepared_fields {
        write_u2(&mut out, field.access);
        write_u2(&mut out, field.name_idx);
        write_u2(&mut out, field.descriptor_idx);
        write_u2(&mut out, 0);
    }
    write_u2(&mut out, prepared_methods.len() as u16);
    for method in &prepared_methods {
        write_u2(&mut out, method.access);
        write_u2(&mut out, method.name_idx);
        write_u2(&mut out, method.descriptor_idx);
        if let Some(code) = &method.code {
            write_u2(&mut out, 1); // one Code attribute
            write_u2(&mut out, code_attr_idx);
            let line_attr_len = if code.lines.is_empty() {
                0usize
            } else {
                6 + 2 + code.lines.len() * 4
            };
            let local_attr_len = if code.locals.is_empty() {
                0usize
            } else {
                6 + 2 + code.locals.len() * 10
            };
            let attr_count: u16 =
                (!code.lines.is_empty()) as u16 + (!code.locals.is_empty()) as u16;
            let code_attr_len = 2 + 2 + 4 + code.bytecodes.len() + 2 + 2
                + line_attr_len
                + local_attr_len;
            write_u4(&mut out, code_attr_len as u32);
            write_u2(&mut out, 0); // max_stack（JVMTI 不提供，界面在 0 时省略显示）
            write_u2(&mut out, code.max_locals);
            write_u4(&mut out, code.bytecodes.len() as u32);
            out.extend_from_slice(&code.bytecodes);
            write_u2(&mut out, 0); // exception_table_length（JVMTI 不提供）
            write_u2(&mut out, attr_count);
            if !code.lines.is_empty() {
                write_u2(&mut out, line_attr_idx);
                write_u4(&mut out, (2 + code.lines.len() * 4) as u32);
                write_u2(&mut out, code.lines.len() as u16);
                for (start_pc, line_number) in &code.lines {
                    write_u2(&mut out, *start_pc);
                    write_u2(&mut out, *line_number);
                }
            }
            if !code.locals.is_empty() {
                write_u2(&mut out, local_attr_idx);
                write_u4(&mut out, (2 + code.locals.len() * 10) as u32);
                write_u2(&mut out, code.locals.len() as u16);
                for local in &code.locals {
                    write_u2(&mut out, local.start_pc);
                    write_u2(&mut out, local.length);
                    write_u2(&mut out, local.name_idx);
                    write_u2(&mut out, local.descriptor_idx);
                    write_u2(&mut out, local.slot);
                }
            }
        } else {
            write_u2(&mut out, 0);
        }
    }
    if let (Some(attr_name_idx), Some(source_idx)) = (source_attr_name_idx, source_idx) {
        write_u2(&mut out, 1);
        write_u2(&mut out, attr_name_idx);
        write_u4(&mut out, 2);
        write_u2(&mut out, source_idx);
    } else {
        write_u2(&mut out, 0);
    }
    Ok(out)
}

unsafe fn reconstruct_class(env: JvmtiEnv, class: JniClass, internal_name: &str) -> Result<Vec<u8>, String> {
    let get_cp: unsafe extern "system" fn(
        JvmtiEnv,
        JniClass,
        *mut c_int,
        *mut c_int,
        *mut *mut u8,
    ) -> c_int = jvmti_fn(env, 146);
    let mut cp_count = 0i32;
    let mut cp_byte_count = 0i32;
    let mut cp_bytes_ptr: *mut u8 = std::ptr::null_mut();
    let rc = get_cp(env, class, &mut cp_count, &mut cp_byte_count, &mut cp_bytes_ptr);
    if rc != JVMTI_ERROR_NONE || cp_bytes_ptr.is_null() || cp_count <= 0 {
        return Err(format!("GetConstantPool 失败（JVMTI 错误 {rc}）"));
    }
    let cp_bytes = std::slice::from_raw_parts(cp_bytes_ptr, cp_byte_count.max(0) as usize).to_vec();
    jvmti_deallocate(env, cp_bytes_ptr as *mut c_void);
    let mut cp = CpEditor::parse(cp_count.clamp(0, u16::MAX as i32) as u16, cp_bytes)?;

    let (minor, major) = class_version(env, class);
    let access = class_modifiers(env, class);
    let source_file = class_source_file(env, class);
    let interfaces = implemented_interfaces(env, class)?;
    let field_ids = class_fields(env, class)?;
    let mut fields = Vec::with_capacity(field_ids.len());
    for field in field_ids {
        fields.push(field_info(env, class, field)?);
    }
    let method_ids = class_methods(env, class)?;
    let mut methods = Vec::with_capacity(method_ids.len());
    for method in method_ids {
        methods.push(method_info(env, method)?);
    }
    let bytes = build_class_file(
        &mut cp,
        minor,
        major,
        access,
        internal_name,
        &interfaces,
        &fields,
        &methods,
        source_file.as_deref(),
    )?;
    // 自检：重建的 class 文件必须能被同一套解析器完整解析。
    crate::bytecode::validate_class_bytes(&bytes)
        .map_err(|error| format!("重建的 class 文件未通过解析校验：{error}"))?;
    Ok(bytes)
}

enum AttachOutcome {
    Captured,
    NotFound,
    Error(String),
}

unsafe fn attach_inner(
    jvm: *mut *const c_void,
    internal_name: &str,
    out_path: &Path,
    method_name: Option<&str>,
) -> AttachOutcome {
    if jvm.is_null() {
        return AttachOutcome::Error("JavaVM 指针为空".to_string());
    }
    let table = *jvm as *const usize;
    let get_env: unsafe extern "system" fn(
        *mut *const c_void,
        *mut *mut c_void,
        c_int,
    ) -> c_int = std::mem::transmute_copy::<usize, _>(&*table.add(6));
    let mut env_ptr: *mut c_void = std::ptr::null_mut();
    let rc = get_env(jvm, &mut env_ptr, JVMTI_VERSION_1_2);
    if rc != 0 || env_ptr.is_null() {
        return AttachOutcome::Error(format!(
            "JVM 未提供 JVMTI 1.2 环境（jni 返回 {rc}）"
        ));
    }
    let env = env_ptr as JvmtiEnv;
    let get_potential: unsafe extern "system" fn(JvmtiEnv, *mut JvmtiCapabilities) -> c_int =
        jvmti_fn(env, 140);
    let mut potential = JvmtiCapabilities { words: [0; 6] };
    let potential_rc = get_potential(env, &mut potential);
    let want = required_capabilities();
    let mut capabilities = JvmtiCapabilities { words: [0; 6] };
    for word in 0..6 {
        capabilities.words[word] = want.words[word] & potential.words[word];
    }
    if potential_rc != JVMTI_ERROR_NONE
        || capabilities.words[0] != want.words[0]
        || capabilities.words[1] != want.words[1]
    {
        return AttachOutcome::Error(format!(
            "目标 JVM 不允许读取字节码/常量池（JVMTI 能力位受限：potential=0x{:08x}/0x{:08x}）",
            potential.words[0], potential.words[1]
        ));
    }
    let add_capabilities: unsafe extern "system" fn(JvmtiEnv, *const JvmtiCapabilities) -> c_int =
        jvmti_fn(env, 142);
    let caps_rc = add_capabilities(env, &capabilities);
    if caps_rc != JVMTI_ERROR_NONE {
        return AttachOutcome::Error(format!(
            "目标 JVM 拒绝授予字节码/常量池读取能力（JVMTI 错误 {caps_rc}）"
        ));
    }
    match select_class(env, internal_name, method_name) {
        Selection::NotFound => AttachOutcome::NotFound,
        Selection::Error(message) => AttachOutcome::Error(message),
        Selection::Found(class) => match reconstruct_class(env, class, internal_name) {
            Ok(bytes) => {
                if let Some(parent) = out_path.parent() {
                    let _ = fs::create_dir_all(parent);
                }
                match fs::write(out_path, &bytes) {
                    Ok(()) => AttachOutcome::Captured,
                    Err(error) => AttachOutcome::Error(format!("写入字节码输出文件失败：{error}")),
                }
            }
            Err(message) => AttachOutcome::Error(message),
        },
    }
}

fn decode_options(options: *const c_char) -> Option<(String, PathBuf, Option<String>)> {
    if options.is_null() {
        return None;
    }
    let text = unsafe { CStr::from_ptr(options) }.to_string_lossy();
    let mut parts = text.split('.');
    let class_name = String::from_utf8(hex_decode(parts.next()?)?).ok()?;
    let out_path = PathBuf::from(String::from_utf8(hex_decode(parts.next()?)?).ok()?);
    let method_text = String::from_utf8(hex_decode(parts.next().unwrap_or(""))?).ok()?;
    let method_name = if method_text.trim().is_empty() {
        None
    } else {
        Some(method_text)
    };
    Some((class_name, out_path, method_name))
}

/// 由 `lib.rs` 导出的 `Agent_OnAttach` 调用。返回 0 表示代理已执行并写入状态文件。
pub(crate) unsafe fn on_attach(jvm: *mut *const c_void, options: *const c_char) -> c_int {
    let Some((class_name, out_path, method_name)) = decode_options(options) else {
        return -1;
    };
    let status_path = status_path_for(&out_path);
    let outcome = match std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        attach_inner(jvm, &class_name, &out_path, method_name.as_deref())
    })) {
        Ok(outcome) => outcome,
        Err(_) => AttachOutcome::Error("JVMTI 代理内部异常".to_string()),
    };
    let status = match outcome {
        AttachOutcome::Captured => "ok".to_string(),
        AttachOutcome::NotFound => "not_found".to_string(),
        AttachOutcome::Error(message) => format!("error:{message}"),
    };
    let _ = fs::write(&status_path, status);
    0
}
