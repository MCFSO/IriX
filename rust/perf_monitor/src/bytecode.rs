//! Java class 文件解析与 JVM 字节码反汇编。
//!
//! 本模块不依赖 `javap`：直接在 Rust 中解析 `.class` 二进制（常量池、字段、方法、
//! Code / LineNumberTable / LocalVariableTable / Exception table / BootstrapMethods），
//! 并按 JVM 规范逐条解码全部标准字节码指令，输出结构化的反汇编结果。
//!
//! class 字节码来源按以下顺序查找：
//! 1. 运行中 JVM 的 `jcmd VM.system_properties`（java.class.path / jdk.module.path / user.dir）；
//! 2. 实例启动命令中的 `-cp/-classpath/--class-path`、`-p/--module-path`、`-jar`；
//! 3. JDK 自带的 `jmods/*.jmod`（`classes/` 前缀）；
//! 4. 实例根目录内受控扫描到的 jar（mods / plugins / libraries 等）。

use crate::{jdk, process, ApiError, ApiResult};
use serde::Serialize;
use serde_json::Value;
use std::collections::HashMap;
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::time::Duration;

const MAX_CLASS_BYTES: usize = 64 * 1024 * 1024;
const MAX_SCAN_JARS: usize = 2500;
const MAX_SCAN_DEPTH: u32 = 6;

const OPCODES: [&str; 202] = [
    "nop",
    "aconst_null",
    "iconst_m1",
    "iconst_0",
    "iconst_1",
    "iconst_2",
    "iconst_3",
    "iconst_4",
    "iconst_5",
    "lconst_0",
    "lconst_1",
    "fconst_0",
    "fconst_1",
    "fconst_2",
    "dconst_0",
    "dconst_1",
    "bipush",
    "sipush",
    "ldc",
    "ldc_w",
    "ldc2_w",
    "iload",
    "lload",
    "fload",
    "dload",
    "aload",
    "iload_0",
    "iload_1",
    "iload_2",
    "iload_3",
    "lload_0",
    "lload_1",
    "lload_2",
    "lload_3",
    "fload_0",
    "fload_1",
    "fload_2",
    "fload_3",
    "dload_0",
    "dload_1",
    "dload_2",
    "dload_3",
    "aload_0",
    "aload_1",
    "aload_2",
    "aload_3",
    "iaload",
    "laload",
    "faload",
    "daload",
    "aaload",
    "baload",
    "caload",
    "saload",
    "istore",
    "lstore",
    "fstore",
    "dstore",
    "astore",
    "istore_0",
    "istore_1",
    "istore_2",
    "istore_3",
    "lstore_0",
    "lstore_1",
    "lstore_2",
    "lstore_3",
    "fstore_0",
    "fstore_1",
    "fstore_2",
    "fstore_3",
    "dstore_0",
    "dstore_1",
    "dstore_2",
    "dstore_3",
    "astore_0",
    "astore_1",
    "astore_2",
    "astore_3",
    "iastore",
    "lastore",
    "fastore",
    "dastore",
    "aastore",
    "bastore",
    "castore",
    "sastore",
    "pop",
    "pop2",
    "dup",
    "dup_x1",
    "dup_x2",
    "dup2",
    "dup2_x1",
    "dup2_x2",
    "swap",
    "iadd",
    "ladd",
    "fadd",
    "dadd",
    "isub",
    "lsub",
    "fsub",
    "dsub",
    "imul",
    "lmul",
    "fmul",
    "dmul",
    "idiv",
    "ldiv",
    "fdiv",
    "ddiv",
    "irem",
    "lrem",
    "frem",
    "drem",
    "ineg",
    "lneg",
    "fneg",
    "dneg",
    "ishl",
    "lshl",
    "ishr",
    "lshr",
    "iushr",
    "lushr",
    "iand",
    "land",
    "ior",
    "lor",
    "ixor",
    "lxor",
    "iinc",
    "i2l",
    "i2f",
    "i2d",
    "l2i",
    "l2f",
    "l2d",
    "f2i",
    "f2l",
    "f2d",
    "d2i",
    "d2l",
    "d2f",
    "i2b",
    "i2c",
    "i2s",
    "lcmp",
    "fcmpl",
    "fcmpg",
    "dcmpl",
    "dcmpg",
    "ifeq",
    "ifne",
    "iflt",
    "ifge",
    "ifgt",
    "ifle",
    "if_icmpeq",
    "if_icmpne",
    "if_icmplt",
    "if_icmpge",
    "if_icmpgt",
    "if_icmple",
    "if_acmpeq",
    "if_acmpne",
    "goto",
    "jsr",
    "ret",
    "tableswitch",
    "lookupswitch",
    "ireturn",
    "lreturn",
    "freturn",
    "dreturn",
    "areturn",
    "return",
    "getstatic",
    "putstatic",
    "getfield",
    "putfield",
    "invokevirtual",
    "invokespecial",
    "invokestatic",
    "invokeinterface",
    "invokedynamic",
    "new",
    "newarray",
    "anewarray",
    "arraylength",
    "athrow",
    "checkcast",
    "instanceof",
    "monitorenter",
    "monitorexit",
    "wide",
    "multianewarray",
    "ifnull",
    "ifnonnull",
    "goto_w",
    "jsr_w",
];

// ===== 结构化输出 =====

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct BytecodeField {
    pub name: String,
    pub descriptor: String,
    pub access_flags: u16,
    pub access_labels: Vec<String>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LineNumberEntry {
    pub start_pc: u16,
    pub line_number: u32,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct LocalVariableEntry {
    pub index: u16,
    pub name: String,
    pub descriptor: String,
    pub start_pc: u16,
    pub length: u16,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ExceptionHandler {
    pub start_pc: u16,
    pub end_pc: u16,
    pub handler_pc: u16,
    pub catch_type: Option<String>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Instruction {
    pub offset: u32,
    pub opcode: u8,
    pub mnemonic: String,
    pub operands: String,
    pub comment: Option<String>,
    pub branch_target: Option<i64>,
    pub cp_index: Option<u16>,
    pub line_number: Option<u32>,
    pub bytes: String,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub switch_targets: Vec<i64>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MethodSummary {
    pub name: String,
    pub descriptor: String,
    pub access_flags: u16,
    pub access_labels: Vec<String>,
    pub has_code: bool,
    pub line_start: Option<u32>,
    pub line_end: Option<u32>,
    pub code_length: u32,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct MethodBytecode {
    pub name: String,
    pub descriptor: String,
    pub access_flags: u16,
    pub access_labels: Vec<String>,
    pub signature: Option<String>,
    pub has_code: bool,
    pub max_stack: u16,
    pub max_locals: u16,
    pub code_length: u32,
    pub stack_map_frames: u32,
    pub line_numbers: Vec<LineNumberEntry>,
    pub local_variables: Vec<LocalVariableEntry>,
    pub exception_table: Vec<ExceptionHandler>,
    pub instructions: Vec<Instruction>,
    pub raw_code_hex: String,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct ClassInfo {
    pub internal_name: String,
    pub class_name: String,
    pub super_name: Option<String>,
    pub interfaces: Vec<String>,
    pub access_flags: u16,
    pub access_labels: Vec<String>,
    pub minor_version: u16,
    pub major_version: u16,
    pub java_version: String,
    pub source_file: Option<String>,
    pub signature: Option<String>,
    pub origin: String,
    pub origin_kind: String,
    pub class_bytes_length: usize,
    pub constant_pool_count: usize,
    pub fields: Vec<BytecodeField>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct BytecodeResult {
    pub class_info: ClassInfo,
    pub methods: Vec<MethodSummary>,
    pub selected_method: Option<MethodBytecode>,
    pub matched_by: Option<String>,
    pub requested_method: Option<String>,
    pub requested_descriptor: Option<String>,
    pub requested_line_number: Option<i64>,
}

// ===== 常量池与解析器 =====

#[derive(Debug, Clone)]
#[allow(dead_code)]
enum CpEntry {
    Unusable,
    Utf8(String),
    Integer(i32),
    Float(f32),
    Long(i64),
    Double(f64),
    Class(u16),
    String(u16),
    Fieldref(u16, u16),
    Methodref(u16, u16),
    InterfaceMethodref(u16, u16),
    NameAndType(u16, u16),
    MethodHandle(u8, u16),
    MethodType(u16),
    Dynamic(u16, u16),
    InvokeDynamic(u16, u16),
    Module(u16),
    Package(u16),
}

struct ByteReader<'a> {
    data: &'a [u8],
    pos: usize,
}

impl<'a> ByteReader<'a> {
    fn new(data: &'a [u8]) -> Self {
        Self { data, pos: 0 }
    }

    fn read_u1(&mut self) -> Result<u8, String> {
        let byte = *self
            .data
            .get(self.pos)
            .ok_or_else(|| "class 文件意外结束".to_string())?;
        self.pos += 1;
        Ok(byte)
    }

    fn read_u2(&mut self) -> Result<u16, String> {
        let hi = self.read_u1()? as u16;
        let lo = self.read_u1()? as u16;
        Ok((hi << 8) | lo)
    }

    fn read_u4(&mut self) -> Result<u32, String> {
        let a = self.read_u1()? as u32;
        let b = self.read_u1()? as u32;
        let c = self.read_u1()? as u32;
        let d = self.read_u1()? as u32;
        Ok((a << 24) | (b << 16) | (c << 8) | d)
    }

    fn read_bytes(&mut self, len: usize) -> Result<&'a [u8], String> {
        let end = self
            .pos
            .checked_add(len)
            .ok_or_else(|| "class 文件长度溢出".to_string())?;
        let slice = self
            .data
            .get(self.pos..end)
            .ok_or_else(|| "class 文件属性长度越界".to_string())?;
        self.pos = end;
        Ok(slice)
    }

    fn skip(&mut self, len: usize) -> Result<(), String> {
        let end = self
            .pos
            .checked_add(len)
            .ok_or_else(|| "class 文件长度溢出".to_string())?;
        if end > self.data.len() {
            return Err("class 文件属性长度越界".to_string());
        }
        self.pos = end;
        Ok(())
    }
}

fn decode_modified_utf8(bytes: &[u8]) -> String {
    let mut units: Vec<u16> = Vec::with_capacity(bytes.len());
    let mut i = 0usize;
    while i < bytes.len() {
        let b = bytes[i];
        if b < 0x80 {
            units.push(b as u16);
            i += 1;
        } else if (b & 0xE0) == 0xC0 && i + 1 < bytes.len() {
            let b2 = bytes[i + 1];
            let value = (((b & 0x1F) as u16) << 6) | ((b2 & 0x3F) as u16);
            units.push(value);
            i += 2;
        } else if (b & 0xF0) == 0xE0 && i + 2 < bytes.len() {
            let b2 = bytes[i + 1];
            let b3 = bytes[i + 2];
            let value = (((b & 0x0F) as u16) << 12)
                | (((b2 & 0x3F) as u16) << 6)
                | ((b3 & 0x3F) as u16);
            units.push(value);
            i += 3;
        } else {
            units.push(0xFFFD);
            i += 1;
        }
    }
    String::from_utf16_lossy(&units)
}

fn cp_utf8(cp: &[CpEntry], index: u16) -> Option<String> {
    match cp.get(index as usize) {
        Some(CpEntry::Utf8(value)) => Some(value.clone()),
        _ => None,
    }
}

fn cp_class_internal(cp: &[CpEntry], index: u16) -> Option<String> {
    match cp.get(index as usize) {
        Some(CpEntry::Class(name_index)) => cp_utf8(cp, *name_index),
        _ => None,
    }
}

fn dotted(internal: &str) -> String {
    // 隐藏类内部名形如 `pkg/Outer$$Lambda/0x0000...`：包名使用 `.`，但保留隐藏后缀的 `/0x`。
    if let Some(index) = internal.find("/0x") {
        format!("{}/{}", internal[..index].replace('/', "."), &internal[index + 1..])
    } else {
        internal.replace('/', ".")
    }
}

fn access_labels(flags: u16, kind: AccessKind) -> Vec<String> {
    let mut labels = Vec::new();
    let mut push = |bit: u16, name: &str| {
        if flags & bit != 0 {
            labels.push(name.to_string());
        }
    };
    match kind {
        AccessKind::Class => {
            push(0x0001, "public");
            push(0x0010, "final");
            push(0x0020, "super");
            push(0x0200, "interface");
            push(0x0400, "abstract");
            push(0x1000, "synthetic");
            push(0x2000, "annotation");
            push(0x4000, "enum");
            push(0x8000, "module");
        }
        AccessKind::Field => {
            push(0x0001, "public");
            push(0x0002, "private");
            push(0x0004, "protected");
            push(0x0008, "static");
            push(0x0010, "final");
            push(0x0040, "volatile");
            push(0x0080, "transient");
            push(0x1000, "synthetic");
            push(0x4000, "enum");
        }
        AccessKind::Method => {
            push(0x0001, "public");
            push(0x0002, "private");
            push(0x0004, "protected");
            push(0x0008, "static");
            push(0x0010, "final");
            push(0x0020, "synchronized");
            push(0x0040, "bridge");
            push(0x0080, "varargs");
            push(0x0100, "native");
            push(0x0400, "abstract");
            push(0x0800, "strictfp");
            push(0x1000, "synthetic");
        }
    }
    labels
}

#[derive(Debug, Clone, Copy)]
enum AccessKind {
    Class,
    Field,
    Method,
}

#[derive(Debug, Clone)]
struct BootstrapMethod {
    method_ref: u16,
    arguments: Vec<u16>,
}

#[derive(Debug, Clone)]
struct CodeData {
    max_stack: u16,
    max_locals: u16,
    code: Vec<u8>,
    exception_table: Vec<ExceptionHandler>,
    line_numbers: Vec<LineNumberEntry>,
    local_variables: Vec<LocalVariableEntry>,
    stack_map_frames: u32,
}

#[derive(Debug, Clone)]
struct ClassMethod {
    name: String,
    descriptor: String,
    access_flags: u16,
    signature: Option<String>,
    code: Option<CodeData>,
}

#[derive(Debug, Clone)]
struct ClassFile {
    access_flags: u16,
    internal_name: String,
    super_name: Option<String>,
    interfaces: Vec<String>,
    minor_version: u16,
    major_version: u16,
    fields: Vec<BytecodeField>,
    methods: Vec<ClassMethod>,
    source_file: Option<String>,
    signature: Option<String>,
    bootstrap_methods: Vec<BootstrapMethod>,
    constant_pool: Vec<CpEntry>,
    constant_pool_count: usize,
}

fn parse_code_attribute(cp: &[CpEntry], bytes: &[u8]) -> Result<CodeData, String> {
    let mut reader = ByteReader::new(bytes);
    let max_stack = reader.read_u2()?;
    let max_locals = reader.read_u2()?;
    let code_len = reader.read_u4()? as usize;
    let code = reader.read_bytes(code_len)?.to_vec();
    let exception_count = reader.read_u2()? as usize;
    let mut exception_table = Vec::with_capacity(exception_count.min(1024));
    for _ in 0..exception_count {
        let start_pc = reader.read_u2()?;
        let end_pc = reader.read_u2()?;
        let handler_pc = reader.read_u2()?;
        let catch_type_index = reader.read_u2()?;
        let catch_type = if catch_type_index == 0 {
            None
        } else {
            cp_class_internal(cp, catch_type_index).map(|name| dotted(&name))
        };
        exception_table.push(ExceptionHandler {
            start_pc,
            end_pc,
            handler_pc,
            catch_type,
        });
    }
    let attribute_count = reader.read_u2()? as usize;
    let mut line_numbers = Vec::new();
    let mut local_variables = Vec::new();
    let mut stack_map_frames = 0u32;
    for _ in 0..attribute_count {
        let name_index = reader.read_u2()?;
        let length = reader.read_u4()? as usize;
        let attribute_bytes = reader.read_bytes(length)?;
        let name = cp_utf8(cp, name_index).unwrap_or_default();
        match name.as_str() {
            "LineNumberTable" => {
                let mut sub = ByteReader::new(attribute_bytes);
                let count = sub.read_u2()? as usize;
                for _ in 0..count {
                    let start_pc = sub.read_u2()?;
                    let line_number = sub.read_u2()? as u32;
                    line_numbers.push(LineNumberEntry {
                        start_pc,
                        line_number,
                    });
                }
            }
            "LocalVariableTable" => {
                let mut sub = ByteReader::new(attribute_bytes);
                let count = sub.read_u2()? as usize;
                for _ in 0..count {
                    let start_pc = sub.read_u2()?;
                    let length = sub.read_u2()?;
                    let name_index = sub.read_u2()?;
                    let descriptor_index = sub.read_u2()?;
                    let index = sub.read_u2()?;
                    let var_name = cp_utf8(cp, name_index).unwrap_or_else(|| "?".to_string());
                    let descriptor =
                        cp_utf8(cp, descriptor_index).unwrap_or_else(|| "?".to_string());
                    local_variables.push(LocalVariableEntry {
                        index,
                        name: var_name,
                        descriptor,
                        start_pc,
                        length,
                    });
                }
            }
            "StackMapTable" => {
                if attribute_bytes.len() >= 2 {
                    stack_map_frames =
                        u16::from_be_bytes([attribute_bytes[0], attribute_bytes[1]]) as u32;
                }
            }
            _ => {}
        }
    }
    line_numbers.sort_by_key(|entry| entry.start_pc);
    local_variables.sort_by_key(|entry| (entry.start_pc, entry.index));
    Ok(CodeData {
        max_stack,
        max_locals,
        code,
        exception_table,
        line_numbers,
        local_variables,
        stack_map_frames,
    })
}

pub(crate) fn validate_class_bytes(bytes: &[u8]) -> Result<(), String> {
    parse_class_file(bytes).map(|_| ())
}

fn parse_class_file(bytes: &[u8]) -> Result<ClassFile, String> {
    let mut reader = ByteReader::new(bytes);
    let magic = reader.read_u4()?;
    if magic != 0xCAFEBABE {
        return Err("不是有效的 Java class 文件（magic 不是 0xCAFEBABE）".to_string());
    }
    let minor_version = reader.read_u2()?;
    let major_version = reader.read_u2()?;
    if major_version < 45 {
        return Err(format!("不支持的 class 文件主版本号 {major_version}"));
    }

    let cp_count = reader.read_u2()? as usize;
    if cp_count == 0 {
        return Err("常量池计数为 0".to_string());
    }
    let mut cp = vec![CpEntry::Unusable; cp_count];
    let mut index = 1usize;
    while index < cp_count {
        let tag = reader.read_u1()?;
        let entry = match tag {
            1 => {
                let len = reader.read_u2()? as usize;
                let raw = reader.read_bytes(len)?;
                CpEntry::Utf8(decode_modified_utf8(raw))
            }
            3 => CpEntry::Integer(reader.read_u4()? as i32),
            4 => CpEntry::Float(f32::from_bits(reader.read_u4()?)),
            5 => {
                let hi = reader.read_u4()? as u64;
                let lo = reader.read_u4()? as u64;
                CpEntry::Long(((hi << 32) | lo) as i64)
            }
            6 => {
                let hi = reader.read_u4()? as u64;
                let lo = reader.read_u4()? as u64;
                CpEntry::Double(f64::from_bits((hi << 32) | lo))
            }
            7 => CpEntry::Class(reader.read_u2()?),
            8 => CpEntry::String(reader.read_u2()?),
            9 => CpEntry::Fieldref(reader.read_u2()?, reader.read_u2()?),
            10 => CpEntry::Methodref(reader.read_u2()?, reader.read_u2()?),
            11 => CpEntry::InterfaceMethodref(reader.read_u2()?, reader.read_u2()?),
            12 => CpEntry::NameAndType(reader.read_u2()?, reader.read_u2()?),
            15 => CpEntry::MethodHandle(reader.read_u1()?, reader.read_u2()?),
            16 => CpEntry::MethodType(reader.read_u2()?),
            17 => CpEntry::Dynamic(reader.read_u2()?, reader.read_u2()?),
            18 => CpEntry::InvokeDynamic(reader.read_u2()?, reader.read_u2()?),
            19 => CpEntry::Module(reader.read_u2()?),
            20 => CpEntry::Package(reader.read_u2()?),
            other => return Err(format!("未知常量池标签 {other}")),
        };
        let wide = matches!(entry, CpEntry::Long(_) | CpEntry::Double(_));
        cp[index] = entry;
        index += if wide { 2 } else { 1 };
    }

    let access_flags = reader.read_u2()?;
    let this_class = reader.read_u2()?;
    let super_class = reader.read_u2()?;
    let internal_name = cp_class_internal(&cp, this_class)
        .ok_or_else(|| format!("this_class #{this_class} 不是有效的类引用"))?;
    let super_name = if super_class == 0 {
        None
    } else {
        cp_class_internal(&cp, super_class).map(|name| dotted(&name))
    };
    let interface_count = reader.read_u2()? as usize;
    let mut interfaces = Vec::with_capacity(interface_count.min(1024));
    for _ in 0..interface_count {
        let idx = reader.read_u2()?;
        if let Some(name) = cp_class_internal(&cp, idx) {
            interfaces.push(dotted(&name));
        }
    }

    let field_count = reader.read_u2()? as usize;
    let mut fields = Vec::with_capacity(field_count.min(1024));
    for _ in 0..field_count {
        let access = reader.read_u2()?;
        let name_idx = reader.read_u2()?;
        let desc_idx = reader.read_u2()?;
        let attr_count = reader.read_u2()? as usize;
        for _ in 0..attr_count {
            let _attr_name = reader.read_u2()?;
            let attr_len = reader.read_u4()? as usize;
            reader.skip(attr_len)?;
        }
        fields.push(BytecodeField {
            name: cp_utf8(&cp, name_idx).unwrap_or_else(|| "?".to_string()),
            descriptor: cp_utf8(&cp, desc_idx).unwrap_or_else(|| "?".to_string()),
            access_flags: access,
            access_labels: access_labels(access, AccessKind::Field),
        });
    }

    let method_count = reader.read_u2()? as usize;
    let mut methods = Vec::with_capacity(method_count.min(4096));
    for _ in 0..method_count {
        let access = reader.read_u2()?;
        let name_idx = reader.read_u2()?;
        let desc_idx = reader.read_u2()?;
        let name = cp_utf8(&cp, name_idx).unwrap_or_else(|| "?".to_string());
        let descriptor = cp_utf8(&cp, desc_idx).unwrap_or_else(|| "?".to_string());
        let attr_count = reader.read_u2()? as usize;
        let mut signature = None;
        let mut code = None;
        for _ in 0..attr_count {
            let attr_name_idx = reader.read_u2()?;
            let attr_len = reader.read_u4()? as usize;
            let attr_bytes = reader.read_bytes(attr_len)?;
            let attr_name = cp_utf8(&cp, attr_name_idx).unwrap_or_default();
            match attr_name.as_str() {
                "Code" => {
                    code = Some(parse_code_attribute(&cp, attr_bytes)?);
                }
                "Signature" => {
                    if attr_bytes.len() >= 2 {
                        let idx = u16::from_be_bytes([attr_bytes[0], attr_bytes[1]]);
                        signature = cp_utf8(&cp, idx);
                    }
                }
                _ => {}
            }
        }
        methods.push(ClassMethod {
            name,
            descriptor,
            access_flags: access,
            signature,
            code,
        });
    }

    let class_attr_count = reader.read_u2()? as usize;
    let mut source_file = None;
    let mut signature = None;
    let mut bootstrap_methods = Vec::new();
    for _ in 0..class_attr_count {
        let attr_name_idx = reader.read_u2()?;
        let attr_len = reader.read_u4()? as usize;
        let attr_bytes = reader.read_bytes(attr_len)?;
        let attr_name = cp_utf8(&cp, attr_name_idx).unwrap_or_default();
        match attr_name.as_str() {
            "SourceFile" => {
                if attr_bytes.len() >= 2 {
                    let idx = u16::from_be_bytes([attr_bytes[0], attr_bytes[1]]);
                    source_file = cp_utf8(&cp, idx);
                }
            }
            "Signature" => {
                if attr_bytes.len() >= 2 {
                    let idx = u16::from_be_bytes([attr_bytes[0], attr_bytes[1]]);
                    signature = cp_utf8(&cp, idx);
                }
            }
            "BootstrapMethods" => {
                let mut sub = ByteReader::new(attr_bytes);
                let count = sub.read_u2()? as usize;
                for _ in 0..count {
                    let method_ref = sub.read_u2()?;
                    let arg_count = sub.read_u2()? as usize;
                    let mut arguments = Vec::with_capacity(arg_count.min(256));
                    for _ in 0..arg_count {
                        arguments.push(sub.read_u2()?);
                    }
                    bootstrap_methods.push(BootstrapMethod {
                        method_ref,
                        arguments,
                    });
                }
            }
            _ => {}
        }
    }

    Ok(ClassFile {
        access_flags,
        internal_name,
        super_name,
        interfaces,
        minor_version,
        major_version,
        fields,
        methods,
        source_file,
        signature,
        bootstrap_methods,
        constant_pool: cp,
        constant_pool_count: cp_count,
    })
}

impl ClassFile {
    fn java_version(&self) -> String {
        if self.major_version >= 45 {
            (self.major_version - 44).to_string()
        } else {
            self.major_version.to_string()
        }
    }
}

// ===== 常量池引用格式化 =====

fn escape_preview(text: &str) -> String {
    let mut result = String::new();
    for ch in text.chars() {
        match ch {
            '\n' => result.push_str("\\n"),
            '\r' => result.push_str("\\r"),
            '\t' => result.push_str("\\t"),
            '"' => result.push_str("\\\""),
            '\\' => result.push_str("\\\\"),
            other => result.push(other),
        }
    }
    truncate_chars(&result, 180)
}

fn truncate_chars(text: &str, max: usize) -> String {
    if text.chars().count() <= max {
        return text.to_string();
    }
    let mut out: String = text.chars().take(max).collect();
    out.push('…');
    out
}

fn format_f32(value: f32) -> String {
    if value.is_nan() {
        "NaN".to_string()
    } else if value.is_infinite() {
        if value.is_sign_positive() {
            "Infinity".to_string()
        } else {
            "-Infinity".to_string()
        }
    } else if value.fract() == 0.0 && value.abs() < 1.0e9 {
        format!("{value:.1}")
    } else {
        format!("{value}")
    }
}

fn format_f64(value: f64) -> String {
    if value.is_nan() {
        "NaN".to_string()
    } else if value.is_infinite() {
        if value.is_sign_positive() {
            "Infinity".to_string()
        } else {
            "-Infinity".to_string()
        }
    } else if value.fract() == 0.0 && value.abs() < 1.0e9 {
        format!("{value:.1}")
    } else {
        format!("{value}")
    }
}

fn name_and_type(cp: &[CpEntry], index: u16) -> (String, String) {
    match cp.get(index as usize) {
        Some(CpEntry::NameAndType(name_idx, desc_idx)) => (
            cp_utf8(cp, *name_idx).unwrap_or_else(|| "?".to_string()),
            cp_utf8(cp, *desc_idx).unwrap_or_else(|| "?".to_string()),
        ),
        _ => ("?".to_string(), "?".to_string()),
    }
}

fn class_ref(cp: &[CpEntry], index: u16) -> String {
    cp_class_internal(cp, index).unwrap_or_else(|| format!("#{index}"))
}

fn field_ref(cp: &[CpEntry], index: u16) -> Option<String> {
    match cp.get(index as usize) {
        Some(CpEntry::Fieldref(class_idx, nat_idx)) => {
            let (name, desc) = name_and_type(cp, *nat_idx);
            Some(format!(
                "Field {}.{}:{}",
                class_ref(cp, *class_idx),
                name,
                desc
            ))
        }
        _ => None,
    }
}

fn method_ref(cp: &[CpEntry], index: u16) -> Option<String> {
    match cp.get(index as usize) {
        Some(CpEntry::Methodref(class_idx, nat_idx)) => {
            let (name, desc) = name_and_type(cp, *nat_idx);
            Some(format!(
                "Method {}.{}:{}",
                class_ref(cp, *class_idx),
                name,
                desc
            ))
        }
        Some(CpEntry::InterfaceMethodref(class_idx, nat_idx)) => {
            let (name, desc) = name_and_type(cp, *nat_idx);
            Some(format!(
                "InterfaceMethod {}.{}:{}",
                class_ref(cp, *class_idx),
                name,
                desc
            ))
        }
        _ => None,
    }
}

fn method_handle_kind_name(kind: u8) -> &'static str {
    match kind {
        1 => "getField",
        2 => "getStatic",
        3 => "putField",
        4 => "putStatic",
        5 => "invokeVirtual",
        6 => "invokeStatic",
        7 => "invokeSpecial",
        8 => "newInvokeSpecial",
        9 => "invokeInterface",
        _ => "unknown",
    }
}

fn any_member_ref(cp: &[CpEntry], index: u16) -> String {
    if let Some(text) = method_ref(cp, index) {
        return text;
    }
    if let Some(text) = field_ref(cp, index) {
        return text;
    }
    match cp.get(index as usize) {
        Some(CpEntry::MethodHandle(kind, ref_idx)) => {
            format!("MethodHandle {} {}", method_handle_kind_name(*kind), any_member_ref(cp, *ref_idx))
        }
        Some(CpEntry::MethodType(desc_idx)) => {
            format!("MethodType {}", cp_utf8(cp, *desc_idx).unwrap_or_default())
        }
        _ => format!("#{index}"),
    }
}

fn ldc_comment(cp: &[CpEntry], index: u16) -> String {
    match cp.get(index as usize) {
        Some(CpEntry::Integer(v)) => format!("int {v}"),
        Some(CpEntry::Float(v)) => format!("float {}f", format_f32(*v)),
        Some(CpEntry::Long(v)) => format!("long {v}l"),
        Some(CpEntry::Double(v)) => format!("double {}d", format_f64(*v)),
        Some(CpEntry::String(s_idx)) => format!(
            "String \"{}\"",
            escape_preview(&cp_utf8(cp, *s_idx).unwrap_or_default())
        ),
        Some(CpEntry::Class(name_idx)) => {
            format!("class {}", cp_utf8(cp, *name_idx).unwrap_or_default())
        }
        Some(CpEntry::MethodHandle(kind, ref_idx)) => format!(
            "MethodHandle {} {}",
            method_handle_kind_name(*kind),
            any_member_ref(cp, *ref_idx)
        ),
        Some(CpEntry::MethodType(desc_idx)) => format!(
            "MethodType {}",
            cp_utf8(cp, *desc_idx).unwrap_or_default()
        ),
        Some(CpEntry::Dynamic(bootstrap, nat_idx)) => {
            let (name, desc) = name_and_type(cp, *nat_idx);
            format!("Dynamic #{bootstrap}:{name}:{desc}")
        }
        _ => format!("#{index}"),
    }
}

fn invokedynamic_comment(
    cp: &[CpEntry],
    bootstrap_methods: &[BootstrapMethod],
    index: u16,
) -> String {
    match cp.get(index as usize) {
        Some(CpEntry::InvokeDynamic(bootstrap_idx, nat_idx)) => {
            let (name, desc) = name_and_type(cp, *nat_idx);
            let mut text = format!("InvokeDynamic #{bootstrap_idx}:{name}:{desc}");
            if let Some(bootstrap) = bootstrap_methods.get(*bootstrap_idx as usize) {
                text.push_str(&format!(
                    " [bootstrap: {}",
                    any_member_ref(cp, bootstrap.method_ref)
                ));
                if !bootstrap.arguments.is_empty() {
                    let previews: Vec<String> = bootstrap
                        .arguments
                        .iter()
                        .take(4)
                        .map(|arg_index| ldc_comment(cp, *arg_index))
                        .collect();
                    text.push_str(&format!(", args: [{}]", previews.join(", ")));
                }
                text.push(']');
            }
            text
        }
        _ => format!("#{index}"),
    }
}

fn newarray_type(atype: u8) -> &'static str {
    match atype {
        4 => "boolean",
        5 => "char",
        6 => "float",
        7 => "double",
        8 => "byte",
        9 => "short",
        10 => "int",
        11 => "long",
        _ => "unknown",
    }
}

// ===== 指令解码 =====

fn take_u1(code: &[u8], p: &mut usize, offset: usize) -> Result<u8, String> {
    let value = *code
        .get(*p)
        .ok_or_else(|| format!("偏移 {offset} 处的指令操作数越界"))?;
    *p += 1;
    Ok(value)
}

fn take_u2_at(code: &[u8], p: &mut usize, offset: usize) -> Result<u16, String> {
    let hi = take_u1(code, p, offset)? as u16;
    let lo = take_u1(code, p, offset)? as u16;
    Ok((hi << 8) | lo)
}

fn take_i2(code: &[u8], p: &mut usize, offset: usize) -> Result<i16, String> {
    Ok(take_u2_at(code, p, offset)? as i16)
}

fn take_i4(code: &[u8], p: &mut usize, offset: usize) -> Result<i32, String> {
    let a = take_u1(code, p, offset)? as u32;
    let b = take_u1(code, p, offset)? as u32;
    let c = take_u1(code, p, offset)? as u32;
    let d = take_u1(code, p, offset)? as u32;
    Ok(((a << 24) | (b << 16) | (c << 8) | d) as i32)
}

fn hex_bytes(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len() * 3);
    for (i, byte) in bytes.iter().enumerate() {
        if i > 0 {
            out.push(' ');
        }
        out.push_str(&format!("{byte:02x}"));
    }
    out
}

fn format_switch_comment(entries: &[(i32, i64)], default_target: i64) -> String {
    let mut parts: Vec<String> = Vec::new();
    let limit = 48usize;
    for (key, target) in entries.iter().take(limit) {
        parts.push(format!("{key}: {target}"));
    }
    if entries.len() > limit {
        parts.push(format!("… (+{} more)", entries.len() - limit));
    }
    parts.push(format!("default: {default_target}"));
    format!("{{ {} }}", parts.join(", "))
}

fn disassemble(
    code: &[u8],
    cp: &[CpEntry],
    bootstrap_methods: &[BootstrapMethod],
    line_table: &[LineNumberEntry],
) -> Result<Vec<Instruction>, String> {
    let mut instructions = Vec::new();
    let mut p = 0usize;
    let mut line_index = 0usize;
    let mut current_line: Option<u32> = None;

    while p < code.len() {
        let offset = p;
        while line_index < line_table.len()
            && line_table[line_index].start_pc as usize <= offset
        {
            current_line = Some(line_table[line_index].line_number);
            line_index += 1;
        }
        let raw_opcode = code[p];
        p += 1;
        let mut opcode = raw_opcode;
        let mut mnemonic = if (raw_opcode as usize) < OPCODES.len() {
            OPCODES[raw_opcode as usize].to_string()
        } else {
            "reserved".to_string()
        };
        let mut operands = String::new();
        let mut comment: Option<String> = None;
        let mut branch_target: Option<i64> = None;
        let mut cp_index: Option<u16> = None;
        let mut switch_targets: Vec<i64> = Vec::new();

        match raw_opcode {
            16 => {
                let value = take_u1(code, &mut p, offset)? as i8;
                operands = value.to_string();
            }
            17 => {
                let value = take_i2(code, &mut p, offset)?;
                operands = value.to_string();
            }
            18 => {
                let idx = take_u1(code, &mut p, offset)? as u16;
                operands = format!("#{idx}");
                comment = Some(ldc_comment(cp, idx));
                cp_index = Some(idx);
            }
            19 | 20 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                operands = format!("#{idx}");
                comment = Some(ldc_comment(cp, idx));
                cp_index = Some(idx);
            }
            21..=25 | 54..=58 | 169 => {
                let idx = take_u1(code, &mut p, offset)?;
                operands = idx.to_string();
            }
            132 => {
                let idx = take_u1(code, &mut p, offset)?;
                let constant = take_u1(code, &mut p, offset)? as i8;
                operands = format!("{idx}, {constant}");
            }
            153..=168 | 198 | 199 => {
                let relative = take_i2(code, &mut p, offset)?;
                let target = offset as i64 + relative as i64;
                operands = target.to_string();
                branch_target = Some(target);
            }
            170 => {
                // tableswitch
                let pad = (4 - (p % 4)) % 4;
                for _ in 0..pad {
                    let _ = take_u1(code, &mut p, offset)?;
                }
                let default_rel = take_i4(code, &mut p, offset)?;
                let low = take_i4(code, &mut p, offset)?;
                let high = take_i4(code, &mut p, offset)?;
                if high < low {
                    return Err(format!("tableswitch 在偏移 {offset} 的 high < low"));
                }
                let count = (high as i64 - low as i64 + 1) as usize;
                if count > 65536 || p + count.saturating_mul(4) > code.len() {
                    return Err(format!("tableswitch 在偏移 {offset} 的跳转表越界"));
                }
                let default_target = offset as i64 + default_rel as i64;
                let mut entries = Vec::with_capacity(count);
                for i in 0..count {
                    let rel = take_i4(code, &mut p, offset)?;
                    let target = offset as i64 + rel as i64;
                    entries.push((low.saturating_add(i as i32), target));
                    switch_targets.push(target);
                }
                operands = format!("default: {default_target}");
                comment = Some(format_switch_comment(&entries, default_target));
                branch_target = Some(default_target);
            }
            171 => {
                // lookupswitch
                let pad = (4 - (p % 4)) % 4;
                for _ in 0..pad {
                    let _ = take_u1(code, &mut p, offset)?;
                }
                let default_rel = take_i4(code, &mut p, offset)?;
                let npairs = take_i4(code, &mut p, offset)?;
                if npairs < 0 || npairs > 65536 {
                    return Err(format!("lookupswitch 在偏移 {offset} 的 npairs 非法"));
                }
                let count = npairs as usize;
                if p + count.saturating_mul(8) > code.len() {
                    return Err(format!("lookupswitch 在偏移 {offset} 的跳转表越界"));
                }
                let default_target = offset as i64 + default_rel as i64;
                let mut entries = Vec::with_capacity(count);
                for _ in 0..count {
                    let key = take_i4(code, &mut p, offset)?;
                    let rel = take_i4(code, &mut p, offset)?;
                    let target = offset as i64 + rel as i64;
                    entries.push((key, target));
                    switch_targets.push(target);
                }
                operands = format!("default: {default_target}");
                comment = Some(format_switch_comment(&entries, default_target));
                branch_target = Some(default_target);
            }
            178..=181 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                operands = format!("#{idx}");
                comment = Some(
                    field_ref(cp, idx).unwrap_or_else(|| format!("Field #{idx}")),
                );
                cp_index = Some(idx);
            }
            182..=184 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                operands = format!("#{idx}");
                comment = Some(
                    method_ref(cp, idx).unwrap_or_else(|| format!("Method #{idx}")),
                );
                cp_index = Some(idx);
            }
            185 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                let count = take_u1(code, &mut p, offset)?;
                let _zero = take_u1(code, &mut p, offset)?;
                operands = format!("#{idx}, {count}");
                comment = Some(
                    method_ref(cp, idx)
                        .unwrap_or_else(|| format!("InterfaceMethod #{idx}")),
                );
                cp_index = Some(idx);
            }
            186 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                let _zero1 = take_u1(code, &mut p, offset)?;
                let _zero2 = take_u1(code, &mut p, offset)?;
                operands = format!("#{idx}, 0");
                comment = Some(invokedynamic_comment(cp, bootstrap_methods, idx));
                cp_index = Some(idx);
            }
            187 | 189 | 192 | 193 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                operands = format!("#{idx}");
                comment = Some(format!("class {}", class_ref(cp, idx)));
                cp_index = Some(idx);
            }
            188 => {
                let atype = take_u1(code, &mut p, offset)?;
                operands = atype.to_string();
                comment = Some(newarray_type(atype).to_string());
            }
            196 => {
                // wide
                let sub = take_u1(code, &mut p, offset)?;
                opcode = sub;
                mnemonic = if (sub as usize) < OPCODES.len() {
                    OPCODES[sub as usize].to_string()
                } else {
                    "reserved".to_string()
                };
                if sub == 132 {
                    let idx = take_u2_at(code, &mut p, offset)?;
                    let constant = take_i2(code, &mut p, offset)?;
                    operands = format!("{idx}, {constant}");
                } else {
                    let idx = take_u2_at(code, &mut p, offset)?;
                    operands = idx.to_string();
                }
            }
            197 => {
                let idx = take_u2_at(code, &mut p, offset)?;
                let dimensions = take_u1(code, &mut p, offset)?;
                operands = format!("#{idx}, {dimensions}");
                comment = Some(format!("class {}", class_ref(cp, idx)));
                cp_index = Some(idx);
            }
            200 | 201 => {
                let relative = take_i4(code, &mut p, offset)?;
                let target = offset as i64 + relative as i64;
                operands = target.to_string();
                branch_target = Some(target);
            }
            _ => {}
        }

        if p > code.len() {
            return Err(format!("偏移 {offset} 处的指令越过代码长度"));
        }
        let raw = &code[offset..p];
        instructions.push(Instruction {
            offset: offset as u32,
            opcode,
            mnemonic,
            operands,
            comment,
            branch_target,
            cp_index,
            line_number: current_line,
            bytes: hex_bytes(raw),
            switch_targets,
        });
        if raw_opcode >= 202 {
            // 保留/未定义指令，无法可靠判断长度，停止继续解码。
            break;
        }
        if p <= offset {
            return Err(format!("偏移 {offset} 处的指令没有前进"));
        }
    }

    Ok(instructions)
}

fn method_detail(
    method: &ClassMethod,
    cp: &[CpEntry],
    bootstrap_methods: &[BootstrapMethod],
) -> Result<MethodBytecode, String> {
    let access_labels = access_labels(method.access_flags, AccessKind::Method);
    match &method.code {
        Some(code) => {
            let instructions = disassemble(
                &code.code,
                cp,
                bootstrap_methods,
                &code.line_numbers,
            )?;
            Ok(MethodBytecode {
                name: method.name.clone(),
                descriptor: method.descriptor.clone(),
                access_flags: method.access_flags,
                access_labels,
                signature: method.signature.clone(),
                has_code: true,
                max_stack: code.max_stack,
                max_locals: code.max_locals,
                code_length: code.code.len() as u32,
                stack_map_frames: code.stack_map_frames,
                line_numbers: code.line_numbers.clone(),
                local_variables: code.local_variables.clone(),
                exception_table: code.exception_table.clone(),
                instructions,
                raw_code_hex: hex_bytes(&code.code),
            })
        }
        None => Ok(MethodBytecode {
            name: method.name.clone(),
            descriptor: method.descriptor.clone(),
            access_flags: method.access_flags,
            access_labels,
            signature: method.signature.clone(),
            has_code: false,
            max_stack: 0,
            max_locals: 0,
            code_length: 0,
            stack_map_frames: 0,
            line_numbers: Vec::new(),
            local_variables: Vec::new(),
            exception_table: Vec::new(),
            instructions: Vec::new(),
            raw_code_hex: String::new(),
        }),
    }
}

fn method_line_range(method: &ClassMethod) -> (Option<u32>, Option<u32>) {
    let Some(code) = &method.code else {
        return (None, None);
    };
    let mut min_line = u32::MAX;
    let mut max_line = 0u32;
    for entry in &code.line_numbers {
        min_line = min_line.min(entry.line_number);
        max_line = max_line.max(entry.line_number);
    }
    if min_line == u32::MAX {
        (None, None)
    } else {
        (Some(min_line), Some(max_line))
    }
}

fn method_has_line(method: &ClassMethod, line_number: u32) -> bool {
    let Some(code) = &method.code else {
        return false;
    };
    if code
        .line_numbers
        .iter()
        .any(|entry| entry.line_number == line_number)
    {
        return true;
    }
    let (Some(min_line), Some(max_line)) = method_line_range(method) else {
        return false;
    };
    line_number >= min_line && line_number <= max_line
}

fn summarize_method(method: &ClassMethod) -> MethodSummary {
    let (line_start, line_end) = method_line_range(method);
    MethodSummary {
        name: method.name.clone(),
        descriptor: method.descriptor.clone(),
        access_flags: method.access_flags,
        access_labels: access_labels(method.access_flags, AccessKind::Method),
        has_code: method.code.is_some(),
        line_start,
        line_end,
        code_length: method
            .code
            .as_ref()
            .map(|code| code.code.len() as u32)
            .unwrap_or(0),
    }
}

fn select_method_index(
    class: &ClassFile,
    method_name: Option<&str>,
    descriptor: Option<&str>,
    line_number: Option<u32>,
) -> Result<(Option<usize>, Option<&'static str>), ApiError> {
    if method_name.is_none() && descriptor.is_none() {
        return Ok((None, None));
    }
    let candidates: Vec<usize> = class
        .methods
        .iter()
        .enumerate()
        .filter(|(_, method)| {
            method_name.map_or(true, |name| method.name == name)
                && descriptor.map_or(true, |desc| method.descriptor == desc)
        })
        .map(|(index, _)| index)
        .collect();
    if candidates.is_empty() {
        let available: Vec<String> = class
            .methods
            .iter()
            .take(24)
            .map(|method| format!("{}{}", method.name, method.descriptor))
            .collect();
        return Err(ApiError::new(
            "method_not_found",
            format!(
                "类 {} 中找不到方法 {}。可用方法：{}",
                dotted(&class.internal_name),
                method_name.unwrap_or("<descriptor>"),
                available.join(", ")
            ),
        ));
    }
    if let Some(line) = line_number {
        if let Some(index) = candidates
            .iter()
            .copied()
            .find(|index| method_has_line(&class.methods[*index], line))
        {
            return Ok((Some(index), Some("line")));
        }
    }
    if descriptor.is_some() && method_name.is_none() {
        return Ok((Some(candidates[0]), Some("descriptor")));
    }
    if let Some(index) = candidates
        .iter()
        .copied()
        .find(|index| class.methods[*index].code.is_some())
    {
        let matched = if descriptor.is_some() {
            "descriptor"
        } else {
            "name"
        };
        return Ok((Some(index), Some(matched)));
    }
    Ok((Some(candidates[0]), Some("name")))
}

// ===== class 字节码定位 =====

struct LocatedClass {
    bytes: Vec<u8>,
    origin: String,
    origin_kind: &'static str,
}

fn find_in_jar(jar_path: &Path, entry_name: &str) -> Option<Vec<u8>> {
    let file = fs::File::open(jar_path).ok()?;
    let mut archive = zip::ZipArchive::new(file).ok()?;
    let mut entry = archive.by_name(entry_name).ok()?;
    if entry.size() as usize > MAX_CLASS_BYTES {
        return None;
    }
    let mut bytes = Vec::with_capacity(entry.size() as usize);
    entry.read_to_end(&mut bytes).ok()?;
    if bytes.len() > MAX_CLASS_BYTES {
        return None;
    }
    Some(bytes)
}

fn split_classpath_spec(spec: &str) -> Vec<String> {
    let trimmed = spec.trim().trim_matches('"');
    if trimmed.is_empty() {
        return Vec::new();
    }
    let os = std::ffi::OsString::from(trimmed);
    let platform = std::env::split_paths(&os)
        .map(|path| path.to_string_lossy().into_owned())
        .collect::<Vec<_>>();
    // 也兼容另一种分隔符（例如在 Linux 上解析到带分号的 Windows 风格配置）。
    if platform.len() == 1 && trimmed.contains(';') && !trimmed.contains(':') {
        return trimmed
            .split(';')
            .filter(|entry| !entry.is_empty())
            .map(|entry| entry.to_string())
            .collect();
    }
    platform
}

fn resolve_relative(raw: &str, base: Option<&Path>) -> PathBuf {
    let path = PathBuf::from(raw);
    if path.is_absolute() {
        path
    } else if let Some(base) = base {
        base.join(path)
    } else {
        path
    }
}

fn expand_classpath_entry(raw: &str, base: Option<&Path>) -> Vec<PathBuf> {
    let mut entry = raw.trim().trim_matches('"').to_string();
    if entry.is_empty() {
        return base.map(|dir| vec![dir.to_path_buf()]).unwrap_or_default();
    }
    if entry.ends_with('*') || entry.ends_with("/*") || entry.ends_with("\\*") {
        let parent_text = entry
            .trim_end_matches('*')
            .trim_end_matches(['/', '\\'])
            .to_string();
        let parent = resolve_relative(&parent_text, base);
        let Ok(entries) = fs::read_dir(&parent) else {
            return Vec::new();
        };
        let mut jars: Vec<PathBuf> = entries
            .flatten()
            .map(|entry| entry.path())
            .filter(|path| {
                path.is_file()
                    && path
                        .extension()
                        .and_then(|ext| ext.to_str())
                        .is_some_and(|ext| ext.eq_ignore_ascii_case("jar"))
            })
            .collect();
        jars.sort();
        return jars;
    }
    entry = raw.trim().trim_matches('"').to_string();
    vec![resolve_relative(&entry, base)]
}

fn split_command_line(text: &str) -> Vec<String> {
    let mut tokens = Vec::new();
    let mut current = String::new();
    let mut quote: Option<char> = None;
    let mut chars = text.chars().peekable();
    while let Some(ch) = chars.next() {
        match quote {
            Some(q) => {
                if ch == q {
                    quote = None;
                } else if ch == '\\' && q == '"' && chars.peek() == Some(&'"') {
                    chars.next();
                    current.push('"');
                } else {
                    current.push(ch);
                }
            }
            None => {
                if ch == '"' || ch == '\'' {
                    quote = Some(ch);
                } else if ch.is_whitespace() {
                    if !current.is_empty() {
                        tokens.push(std::mem::take(&mut current));
                    }
                } else {
                    current.push(ch);
                }
            }
        }
    }
    if !current.is_empty() {
        tokens.push(current);
    }
    tokens
}

struct CommandParse {
    classpath_specs: Vec<String>,
    module_path_specs: Vec<String>,
    jar_target: Option<String>,
}

fn parse_start_command(command: &str) -> CommandParse {
    let tokens = split_command_line(command);
    let mut parsed = CommandParse {
        classpath_specs: Vec::new(),
        module_path_specs: Vec::new(),
        jar_target: None,
    };
    let mut i = 0usize;
    while i < tokens.len() {
        let token = &tokens[i];
        match token.as_str() {
            "-cp" | "-classpath" | "--class-path" => {
                if let Some(value) = tokens.get(i + 1) {
                    parsed.classpath_specs.push(value.clone());
                    i += 2;
                    continue;
                }
            }
            "-p" | "--module-path" => {
                if let Some(value) = tokens.get(i + 1) {
                    parsed.module_path_specs.push(value.clone());
                    i += 2;
                    continue;
                }
            }
            "-jar" => {
                if let Some(value) = tokens.get(i + 1) {
                    parsed.jar_target = Some(value.clone());
                    i += 2;
                    continue;
                }
            }
            _ => {
                if let Some(value) = token.strip_prefix("-Djava.class.path=") {
                    parsed.classpath_specs.push(value.to_string());
                } else if let Some(value) = token.strip_prefix("--class-path=") {
                    parsed.classpath_specs.push(value.to_string());
                } else if let Some(value) = token.strip_prefix("-classpath=") {
                    parsed.classpath_specs.push(value.to_string());
                }
            }
        }
        i += 1;
    }
    parsed
}

fn unescape_java_properties(value: &str) -> String {
    let needs_unescape = value.contains("\\\\") || value.contains("\\:") || value.contains("\\=");
    if !needs_unescape {
        return value.to_string();
    }
    let chars: Vec<char> = value.chars().collect();
    let mut out = String::with_capacity(value.len());
    let mut i = 0usize;
    while i < chars.len() {
        let ch = chars[i];
        if ch == '\\' && i + 1 < chars.len() {
            let next = chars[i + 1];
            match next {
                'u' if i + 5 < chars.len() => {
                    let hex: String = chars[i + 2..i + 6].iter().collect();
                    if let Ok(code) = u32::from_str_radix(&hex, 16) {
                        if let Some(ch) = char::from_u32(code) {
                            out.push(ch);
                            i += 6;
                            continue;
                        }
                    }
                    out.push(next);
                    i += 2;
                }
                't' => {
                    out.push('\t');
                    i += 2;
                }
                'n' => {
                    out.push('\n');
                    i += 2;
                }
                'r' => {
                    out.push('\r');
                    i += 2;
                }
                'f' => {
                    out.push('\u{000c}');
                    i += 2;
                }
                other => {
                    out.push(other);
                    i += 2;
                }
            }
        } else {
            out.push(ch);
            i += 1;
        }
    }
    out
}

pub(crate) fn parse_properties_text(text: &str) -> HashMap<String, String> {
    let mut map = HashMap::new();
    for line in text.lines() {
        let line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some((key, value)) = line.split_once('=') {
            let key = key.trim();
            if key.is_empty() {
                continue;
            }
            map.insert(key.to_string(), unescape_java_properties(value.trim()));
        }
    }
    map
}

fn live_system_properties(pid: u32, hint: Option<&str>) -> Option<HashMap<String, String>> {
    let resolved = process::resolve_jvm_pid(pid);
    let tools = jdk::locate_tools(resolved, hint).ok()?;
    let output = jdk::run_tool(
        &tools.jcmd,
        &[resolved.to_string(), "VM.system_properties".to_string()],
        Duration::from_secs(6),
    )
    .ok()?;
    let text = if output.stdout.trim().is_empty() {
        output.stderr
    } else {
        output.stdout
    };
    let map = parse_properties_text(&text);
    if map.is_empty() {
        None
    } else {
        Some(map)
    }
}

fn jdk_home_from(
    runtime_hint: Option<&str>,
    properties: Option<&HashMap<String, String>>,
) -> Option<PathBuf> {
    if let Some(props) = properties {
        if let Some(home) = props.get("java.home") {
            let path = PathBuf::from(home);
            if path.join("jmods").is_dir() {
                return Some(path);
            }
            if path.join("..").join("jmods").is_dir() {
                return Some(path.join(".."));
            }
        }
    }
    if let Some(hint) = runtime_hint {
        let hint = hint.trim().trim_matches('"');
        if !hint.is_empty() {
            let path = PathBuf::from(hint);
            if path.is_dir() && path.join("jmods").is_dir() {
                return Some(path);
            }
            if path.is_file() {
                if let Some(bin) = path.parent() {
                    if let Some(home) = bin.parent() {
                        if home.join("jmods").is_dir() {
                            return Some(home.to_path_buf());
                        }
                        // JDK 8 风格 jre/bin/java
                        if bin.file_name().and_then(|n| n.to_str()) == Some("bin")
                            && home.file_name().and_then(|n| n.to_str()) == Some("jre")
                        {
                            if let Some(root) = home.parent() {
                                if root.join("jmods").is_dir() {
                                    return Some(root.to_path_buf());
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if let Some(java_home) = std::env::var_os("JAVA_HOME") {
        let path = PathBuf::from(java_home);
        if path.join("jmods").is_dir() {
            return Some(path);
        }
    }
    None
}

fn find_jmods_dir(jdk_home: Option<&Path>) -> Option<PathBuf> {
    let home = jdk_home?;
    let dir = home.join("jmods");
    dir.is_dir().then_some(dir)
}

fn find_in_jmods(jmods_dir: &Path, internal_name: &str) -> Option<LocatedClass> {
    let entries = fs::read_dir(jmods_dir).ok()?;
    let mut jmods: Vec<PathBuf> = entries
        .flatten()
        .map(|entry| entry.path())
        .filter(|path| {
            path.is_file()
                && path
                    .extension()
                    .and_then(|ext| ext.to_str())
                    .is_some_and(|ext| ext.eq_ignore_ascii_case("jmod"))
        })
        .collect();
    if jmods.is_empty() {
        return None;
    }
    jmods.sort_by_key(|path| {
        let name = path
            .file_name()
            .and_then(|name| name.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();
        if name == "java.base.jmod" {
            0
        } else {
            1
        }
    });
    let entry_name = format!("classes/{internal_name}.class");
    for jmod in jmods {
        if let Some(bytes) = find_in_jar(&jmod, &entry_name) {
            return Some(LocatedClass {
                bytes,
                origin: format!("{}!{entry_name}", jmod.to_string_lossy()),
                origin_kind: "jdkJmod",
            });
        }
    }
    None
}

fn scan_instance_jars(root: &Path) -> Vec<PathBuf> {
    let mut jars: Vec<(u8, u32, PathBuf)> = Vec::new();
    let mut stack: Vec<(PathBuf, u32)> = vec![(root.to_path_buf(), 0)];
    let skip_dirs = [
        "world",
        "worlds",
        "logs",
        "crash-reports",
        "backups",
        "performance",
        "terracotta",
        ".git",
        "node_modules",
        "region",
        "poi",
        "entities",
        "data",
        "cache",
        "versions",
    ];
    let mut visited = 0usize;
    while let Some((dir, depth)) = stack.pop() {
        if jars.len() >= MAX_SCAN_JARS || visited > 20_000 {
            break;
        }
        let Ok(entries) = fs::read_dir(&dir) else {
            continue;
        };
        visited += 1;
        let mut children: Vec<PathBuf> = Vec::new();
        for entry in entries.flatten() {
            let path = entry.path();
            let name = entry.file_name().to_string_lossy().to_ascii_lowercase();
            if path.is_dir() {
                if depth >= MAX_SCAN_DEPTH {
                    continue;
                }
                if name.starts_with("world")
                    || skip_dirs.iter().any(|skip| *skip == name)
                    || name.starts_with('.')
                {
                    continue;
                }
                children.push(path);
            } else if name.ends_with(".jar") {
                if jars.len() < MAX_SCAN_JARS {
                    let rank = if depth == 0 {
                        0
                    } else if name.contains("mods") || name.contains("plugin") {
                        1
                    } else {
                        2
                    };
                    // 子目录名在父路径中；直接按深度粗排。
                    jars.push((depth.min(2) as u8, rank, path));
                }
            }
        }
        children.sort();
        for child in children.into_iter().rev() {
            stack.push((child, depth + 1));
        }
    }
    jars.sort_by(|a, b| a.0.cmp(&b.0).then(a.1.cmp(&b.1)).then(a.2.cmp(&b.2)));
    jars.into_iter().map(|(_, _, path)| path).collect()
}

fn validate_internal_class_name(class_name: &str) -> ApiResult<String> {
    let trimmed = class_name.trim();
    if trimmed.is_empty() || trimmed.len() > 512 {
        return Err(ApiError::new("invalid_arguments", "class 名不能为空或过长"));
    }
    let normalized = trimmed
        .trim_end_matches(".class")
        .replace('.', "/");
    if normalized.starts_with('/')
        || normalized.ends_with('/')
        || normalized.contains("//")
        || normalized.contains('\\')
        || normalized.contains('\0')
        || normalized.chars().any(|ch| ch.is_control())
    {
        return Err(ApiError::new("invalid_arguments", "class 名不合法"));
    }
    if normalized
        .split('/')
        .any(|component| component.is_empty() || component == "." || component == "..")
    {
        return Err(ApiError::new("invalid_arguments", "class 名包含非法路径段"));
    }
    Ok(normalized)
}

fn locate_class_bytes(
    internal_name: &str,
    pid: Option<u32>,
    runtime_hint: Option<&str>,
    instance_root: Option<&Path>,
    start_command: Option<&str>,
) -> ApiResult<LocatedClass> {
    let mut searched_dirs: Vec<String> = Vec::new();
    let mut searched_jars: Vec<String> = Vec::new();
    let mut searched_jmods = false;
    let mut searched_roots = 0usize;

    let properties = match pid {
        Some(pid) if pid > 0 => live_system_properties(pid, runtime_hint),
        _ => None,
    };

    let base_dir: Option<PathBuf> = properties
        .as_ref()
        .and_then(|props| props.get("user.dir").cloned())
        .map(PathBuf::from)
        .filter(|path| path.is_dir())
        .or_else(|| instance_root.map(Path::to_path_buf));

    let mut classpath_raw: Vec<String> = Vec::new();
    let mut module_path_raw: Vec<String> = Vec::new();
    let mut jar_target: Option<PathBuf> = None;
    let parsed_command = start_command.map(parse_start_command);
    if let Some(command) = &parsed_command {
        classpath_raw.extend(command.classpath_specs.iter().cloned());
        module_path_raw.extend(command.module_path_specs.iter().cloned());
    }
    if let Some(props) = &properties {
        if let Some(cp) = props.get("java.class.path") {
            classpath_raw.push(cp.clone());
        }
        if let Some(mp) = props.get("jdk.module.path") {
            module_path_raw.push(mp.clone());
        }
    }
    if let Some(command) = &parsed_command {
        if let Some(jar) = &command.jar_target {
            jar_target = Some(resolve_relative(jar, base_dir.as_deref().or(instance_root)));
        }
    }

    // 1) classpath 目录 / jar
    let mut classpath_entries: Vec<PathBuf> = Vec::new();
    for spec in &classpath_raw {
        for part in split_classpath_spec(spec) {
            for entry in expand_classpath_entry(&part, base_dir.as_deref().or(instance_root)) {
                classpath_entries.push(entry);
            }
        }
    }
    if let Some(jar) = &jar_target {
        classpath_entries.push(jar.clone());
    }
    for spec in &module_path_raw {
        for part in split_classpath_spec(spec) {
            for entry in expand_classpath_entry(&part, base_dir.as_deref().or(instance_root)) {
                classpath_entries.push(entry);
            }
        }
    }

    let relative_class_path = format!("{internal_name}.class");
    for entry in &classpath_entries {
        if entry.is_file() {
            if let Some(bytes) = find_in_jar(entry, &relative_class_path) {
                return Ok(LocatedClass {
                    bytes,
                    origin: format!("{}!{relative_class_path}", entry.to_string_lossy()),
                    origin_kind: "classpathJar",
                });
            }
            searched_jars.push(entry.to_string_lossy().into_owned());
        } else if entry.is_dir() {
            let candidate = entry.join(&relative_class_path);
            if candidate.is_file() {
                let bytes = fs::read(&candidate).map_err(|e| {
                    ApiError::new(
                        "io_error",
                        format!("无法读取 class 文件 {}：{e}", candidate.display()),
                    )
                })?;
                if bytes.len() > MAX_CLASS_BYTES {
                    return Err(ApiError::new(
                        "class_file_too_large",
                        format!("class 文件超过 {} MB 上限", MAX_CLASS_BYTES / 1024 / 1024),
                    ));
                }
                return Ok(LocatedClass {
                    bytes,
                    origin: candidate.to_string_lossy().into_owned(),
                    origin_kind: "classpathDir",
                });
            }
            searched_dirs.push(entry.to_string_lossy().into_owned());
        }
    }

    // 2) JDK jmods（JDK 自带的 java.* / jdk.* / 平台模块类）
    let jdk_home = jdk_home_from(runtime_hint, properties.as_ref());
    if let Some(jmods_dir) = find_jmods_dir(jdk_home.as_deref()) {
        searched_jmods = true;
        if let Some(found) = find_in_jmods(&jmods_dir, internal_name) {
            return Ok(found);
        }
    }

    // 3) 实例目录内 jar 扫描（mods / plugins / libraries / 根目录）
    if let Some(root) = instance_root {
        if root.is_dir() {
            for jar in scan_instance_jars(root) {
                if classpath_entries.iter().any(|entry| entry == &jar) {
                    continue;
                }
                searched_roots += 1;
                if let Some(bytes) = find_in_jar(&jar, &relative_class_path) {
                    return Ok(LocatedClass {
                        bytes,
                        origin: format!("{}!{relative_class_path}", jar.to_string_lossy()),
                        origin_kind: "instanceJar",
                    });
                }
                if searched_jars.len() < 24 {
                    searched_jars.push(jar.to_string_lossy().into_owned());
                }
            }
        }
    }

    // 4) 实例根目录下的目录式 class（例如 classes/）
    if let Some(root) = instance_root {
        let candidate = root.join(&relative_class_path);
        if candidate.is_file() {
            let bytes = fs::read(&candidate).map_err(|e| {
                ApiError::new(
                    "io_error",
                    format!("无法读取 class 文件 {}：{e}", candidate.display()),
                )
            })?;
            return Ok(LocatedClass {
                bytes,
                origin: candidate.to_string_lossy().into_owned(),
                origin_kind: "instanceDir",
            });
        }
    }

    let mut detail = String::new();
    if searched_dirs.is_empty()
        && searched_jars.is_empty()
        && !searched_jmods
        && searched_roots == 0
    {
        detail.push_str("未获得任何 classpath、JDK jmods 或实例目录信息");
    } else {
        if !searched_dirs.is_empty() {
            detail.push_str(&format!(
                "已检查目录 {} 个（如 {}）；",
                searched_dirs.len(),
                searched_dirs.iter().take(2).cloned().collect::<Vec<_>>().join(", ")
            ));
        }
        if !searched_jars.is_empty() {
            detail.push_str(&format!(
                "已检查 jar {} 个（如 {}）；",
                searched_jars.len(),
                searched_jars.iter().take(2).cloned().collect::<Vec<_>>().join(", ")
            ));
        }
        if searched_jmods {
            detail.push_str("已检查 JDK jmods；");
        }
        if searched_roots > 0 {
            detail.push_str(&format!("已扫描实例目录下 jar {} 个；", searched_roots));
        }
    }
    Err(ApiError::new(
        "class_not_found",
        format!(
            "找不到 {} 的字节码文件（{}）。该类可能由自定义类加载器动态生成，或来自未纳入扫描的目录。",
            dotted(internal_name),
            detail.trim_end_matches('；')
        ),
    ))
}

fn looks_like_hidden_class(internal_name: &str) -> bool {
    internal_name.contains("/0x") || internal_name.contains("$$Lambda")
}

fn read_from_live_jvm(
    pid: Option<u32>,
    runtime_hint: Option<&str>,
    internal_name: &str,
    method_name: Option<&str>,
) -> ApiResult<Option<LocatedClass>> {
    let Some(pid) = pid.filter(|pid| *pid > 0) else {
        return Ok(None);
    };
    match crate::agent::capture_loaded_class(pid, runtime_hint, internal_name, method_name) {
        Ok(Some(captured)) => Ok(Some(LocatedClass {
            bytes: captured.bytes,
            origin: captured.origin,
            origin_kind: "jvmtiMemory",
        })),
        Ok(None) => Ok(None),
        Err(error) => Err(error),
    }
}

/// 读取并解析 Java 字节码。参数：className，可选 methodName / descriptor /
/// lineNumber / pid / runtimeHint / instanceRoot / startCommand。
pub fn read_bytecode(args: &Value) -> ApiResult<Value> {
    let raw_class_name = args
        .get("className")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|name| !name.is_empty())
        .ok_or_else(|| ApiError::new("invalid_arguments", "缺少参数 className"))?;
    let internal_name = validate_internal_class_name(raw_class_name)?;
    let method_name = args
        .get("methodName")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|name| !name.is_empty());
    let descriptor = args
        .get("descriptor")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|name| !name.is_empty());
    let line_number = args
        .get("lineNumber")
        .and_then(Value::as_i64)
        .filter(|line| *line > 0 && *line <= u32::MAX as i64)
        .map(|line| line as u32);
    let pid = args
        .get("pid")
        .and_then(Value::as_u64)
        .filter(|pid| *pid > 0 && *pid <= u32::MAX as u64)
        .map(|pid| pid as u32);
    let runtime_hint = args
        .get("runtimeHint")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|text| !text.is_empty());
    let instance_root = args
        .get("instanceRoot")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|text| !text.is_empty())
        .map(PathBuf::from);
    let start_command = args
        .get("startCommand")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|text| !text.is_empty());

    let located = match locate_class_bytes(
        &internal_name,
        pid,
        runtime_hint,
        instance_root.as_deref(),
        start_command,
    ) {
        Ok(found) => found,
        Err(error) if error.code == "class_not_found" => {
            match read_from_live_jvm(pid, runtime_hint, &internal_name, method_name) {
                Ok(Some(found)) => found,
                Ok(None) => {
                    if looks_like_hidden_class(&internal_name) {
                        let message = if pid.is_some() {
                            format!(
                                "在运行中的 JVM 中没有找到已加载的隐藏类 {}；它可能已被卸载或尚未定义",
                                dotted(&internal_name)
                            )
                        } else {
                            format!(
                                "隐藏类 {} 只存在于运行中的 JVM 内存里，读取字节码时实例需处于运行状态",
                                dotted(&internal_name)
                            )
                        };
                        return Err(ApiError::new("hidden_class_unavailable", message));
                    }
                    return Err(error);
                }
                Err(agent_error) => {
                    if looks_like_hidden_class(&internal_name) {
                        return Err(agent_error);
                    }
                    return Err(error);
                }
            }
        }
        Err(other) => return Err(other),
    };

    let parsed = parse_class_file(&located.bytes).map_err(|message| {
        ApiError::new(
            "bytecode_failed",
            format!("{} 的 class 文件解析失败：{message}", dotted(&internal_name)),
        )
    })?;

    let (selected_index, matched_by) =
        select_method_index(&parsed, method_name, descriptor, line_number)?;

    let methods: Vec<MethodSummary> = parsed.methods.iter().map(summarize_method).collect();
    let selected_method = match selected_index {
        Some(index) => Some(method_detail(
            &parsed.methods[index],
            &parsed.constant_pool,
            &parsed.bootstrap_methods,
        )
        .map_err(|message| {
            ApiError::new(
                "bytecode_failed",
                format!("反汇编 {} 失败：{message}", parsed.methods[index].name),
            )
        })?),
        None => None,
    };

    let class_info = ClassInfo {
        internal_name: parsed.internal_name.clone(),
        class_name: dotted(&parsed.internal_name),
        super_name: parsed.super_name.clone(),
        interfaces: parsed.interfaces.clone(),
        access_flags: parsed.access_flags,
        access_labels: access_labels(parsed.access_flags, AccessKind::Class),
        minor_version: parsed.minor_version,
        major_version: parsed.major_version,
        java_version: parsed.java_version(),
        source_file: parsed.source_file.clone(),
        signature: parsed.signature.clone(),
        origin: located.origin,
        origin_kind: located.origin_kind.to_string(),
        class_bytes_length: located.bytes.len(),
        constant_pool_count: parsed.constant_pool_count,
        fields: parsed.fields.clone(),
    };

    let result = BytecodeResult {
        class_info,
        methods,
        selected_method,
        matched_by: matched_by.map(str::to_string),
        requested_method: method_name.map(str::to_string),
        requested_descriptor: descriptor.map(str::to_string),
        requested_line_number: line_number.map(|line| line as i64),
    };
    serde_json::to_value(result)
        .map_err(|e| ApiError::new("internal_error", format!("无法序列化字节码结果：{e}")))
}

// ===== 单元测试 =====

#[cfg(test)]
mod tests {
    use super::*;

    fn u1(out: &mut Vec<u8>, value: u8) {
        out.push(value);
    }
    fn u2(out: &mut Vec<u8>, value: u16) {
        out.extend_from_slice(&value.to_be_bytes());
    }
    fn u4(out: &mut Vec<u8>, value: u32) {
        out.extend_from_slice(&value.to_be_bytes());
    }
    fn utf8_entry(out: &mut Vec<u8>, text: &str) {
        u1(out, 1);
        u2(out, text.len() as u16);
        out.extend_from_slice(text.as_bytes());
    }

    /// 构造一个含 add/main 两个方法的 class：
    /// add: iload_1; iload_2; iadd; ireturn（LineNumberTable: 0 -> 10）
    /// main: getstatic System.out; ldc "hi"; invokevirtual println; return
    fn sample_class_bytes() -> Vec<u8> {
        // 常量池布局（索引从 1 开始）：
        // 1 Utf8 com/example/Demo
        // 2 Class #1
        // 3 Utf8 java/lang/Object
        // 4 Class #3
        // 5 Utf8 add
        // 6 Utf8 (II)I
        // 7 Utf8 Code
        // 8 Utf8 LineNumberTable
        // 9 Utf8 Demo.java
        // 10 Utf8 SourceFile
        // 11 Utf8 main
        // 12 Utf8 ([Ljava/lang/String;)V
        // 13 Utf8 java/lang/System
        // 14 Class #13
        // 15 Utf8 out
        // 16 Utf8 Ljava/io/PrintStream;
        // 17 NameAndType #15:#16
        // 18 Fieldref #14,#17
        // 19 Utf8 java/io/PrintStream
        // 20 Class #19
        // 21 Utf8 println
        // 22 Utf8 (Ljava/lang/String;)V
        // 23 NameAndType #21:#22
        // 24 Methodref #20,#23
        // 25 Utf8 hi
        // 26 String #25
        let mut cp = Vec::new();
        utf8_entry(&mut cp, "com/example/Demo"); // 1
        u1(&mut cp, 7);
        u2(&mut cp, 1); // 2 Class
        utf8_entry(&mut cp, "java/lang/Object"); // 3
        u1(&mut cp, 7);
        u2(&mut cp, 3); // 4 Class
        utf8_entry(&mut cp, "add"); // 5
        utf8_entry(&mut cp, "(II)I"); // 6
        utf8_entry(&mut cp, "Code"); // 7
        utf8_entry(&mut cp, "LineNumberTable"); // 8
        utf8_entry(&mut cp, "Demo.java"); // 9
        utf8_entry(&mut cp, "SourceFile"); // 10
        utf8_entry(&mut cp, "main"); // 11
        utf8_entry(&mut cp, "([Ljava/lang/String;)V"); // 12
        utf8_entry(&mut cp, "java/lang/System"); // 13
        u1(&mut cp, 7);
        u2(&mut cp, 13); // 14
        utf8_entry(&mut cp, "out"); // 15
        utf8_entry(&mut cp, "Ljava/io/PrintStream;"); // 16
        u1(&mut cp, 12);
        u2(&mut cp, 15);
        u2(&mut cp, 16); // 17 NameAndType
        u1(&mut cp, 9);
        u2(&mut cp, 14);
        u2(&mut cp, 17); // 18 Fieldref
        utf8_entry(&mut cp, "java/io/PrintStream"); // 19
        u1(&mut cp, 7);
        u2(&mut cp, 19); // 20
        utf8_entry(&mut cp, "println"); // 21
        utf8_entry(&mut cp, "(Ljava/lang/String;)V"); // 22
        u1(&mut cp, 12);
        u2(&mut cp, 21);
        u2(&mut cp, 22); // 23 NameAndType
        u1(&mut cp, 10);
        u2(&mut cp, 20);
        u2(&mut cp, 23); // 24 Methodref
        utf8_entry(&mut cp, "hi"); // 25
        u1(&mut cp, 8);
        u2(&mut cp, 25); // 26 String

        fn method(out: &mut Vec<u8>, access: u16, name: u16, desc: u16, code: &[u8], max_stack: u16, max_locals: u16, line: u16) {
            u2(out, access);
            u2(out, name);
            u2(out, desc);
            u2(out, 1); // 1 attribute: Code
            u2(out, 7); // Code
            // max_stack(2) + max_locals(2) + code_length(4) + code + ex_len(2)
            // + attrs_count(2) + LineNumberTable attr(name 2 + len 4 + payload 6)
            let code_attr_len = (2 + 2 + 4 + code.len() + 2 + 2 + 12) as u32;
            u4(out, code_attr_len);
            u2(out, max_stack);
            u2(out, max_locals);
            u4(out, code.len() as u32);
            out.extend_from_slice(code);
            u2(out, 0); // exception_table_length
            u2(out, 1); // attributes
            u2(out, 8); // LineNumberTable
            u4(out, 6);
            u2(out, 1); // entries
            u2(out, 0); // start_pc
            u2(out, line);
        }

        let mut out = Vec::new();
        u4(&mut out, 0xCAFEBABE);
        u2(&mut out, 0);
        u2(&mut out, 65); // Java 21
        u2(&mut out, 27); // constant_pool_count (1..26)
        out.extend_from_slice(&cp);
        u2(&mut out, 0x0021); // public super
        u2(&mut out, 2); // this
        u2(&mut out, 4); // super
        u2(&mut out, 0); // interfaces
        u2(&mut out, 0); // fields

        u2(&mut out, 2); // methods
        // add
        method(&mut out, 0x0009, 5, 6, &[0x1b, 0x1c, 0x60, 0xac], 2, 3, 10);
        // main: getstatic #18 (3 bytes), ldc #26 (2), invokevirtual #24 (3), return (1)
        method(
            &mut out,
            0x0009,
            11,
            12,
            &[0xb2, 0x00, 0x12, 0x12, 0x1a, 0xb6, 0x00, 0x18, 0xb1],
            2,
            1,
            20,
        );

        u2(&mut out, 1); // class attributes
        u2(&mut out, 10); // SourceFile
        u4(&mut out, 2);
        u2(&mut out, 9);
        out
    }

    #[test]
    fn parses_class_and_disassembles_methods() {
        let bytes = sample_class_bytes();
        let parsed = parse_class_file(&bytes).expect("class should parse");
        assert_eq!(parsed.internal_name, "com/example/Demo");
        assert_eq!(parsed.super_name.as_deref(), Some("java.lang.Object"));
        assert_eq!(parsed.major_version, 65);
        assert_eq!(parsed.source_file.as_deref(), Some("Demo.java"));
        assert_eq!(parsed.methods.len(), 2);

        let add = &parsed.methods[0];
        assert_eq!(add.name, "add");
        assert_eq!(add.descriptor, "(II)I");
        let detail = method_detail(add, &parsed.constant_pool, &parsed.bootstrap_methods)
            .expect("add should disassemble");
        let mnemonics: Vec<&str> = detail
            .instructions
            .iter()
            .map(|instr| instr.mnemonic.as_str())
            .collect();
        assert_eq!(mnemonics, vec!["iload_1", "iload_2", "iadd", "ireturn"]);
        assert_eq!(detail.instructions[0].offset, 0);
        assert_eq!(detail.instructions[1].offset, 1);
        assert_eq!(detail.instructions[3].offset, 3);
        assert_eq!(detail.instructions[0].line_number, Some(10));
        assert_eq!(detail.max_stack, 2);
        assert_eq!(detail.max_locals, 3);
        assert_eq!(detail.instructions[0].bytes, "1b");

        let main = &parsed.methods[1];
        let main_detail =
            method_detail(main, &parsed.constant_pool, &parsed.bootstrap_methods).unwrap();
        let main_mnemonics: Vec<&str> = main_detail
            .instructions
            .iter()
            .map(|instr| instr.mnemonic.as_str())
            .collect();
        assert_eq!(
            main_mnemonics,
            vec!["getstatic", "ldc", "invokevirtual", "return"]
        );
        assert_eq!(
            main_detail.instructions[0].comment.as_deref(),
            Some("Field java/lang/System.out:Ljava/io/PrintStream;")
        );
        assert_eq!(
            main_detail.instructions[1].comment.as_deref(),
            Some("String \"hi\"")
        );
        assert_eq!(
            main_detail.instructions[2].comment.as_deref(),
            Some("Method java/io/PrintStream.println:(Ljava/lang/String;)V")
        );
        assert_eq!(main_detail.instructions[3].offset, 8);
    }

    #[test]
    fn selects_method_by_name_descriptor_and_line() {
        let parsed = parse_class_file(&sample_class_bytes()).unwrap();
        let (idx, by) = select_method_index(&parsed, Some("add"), None, None).unwrap();
        assert_eq!(idx, Some(0));
        assert_eq!(by, Some("name"));
        let (idx, by) = select_method_index(&parsed, None, Some("([Ljava/lang/String;)V"), None).unwrap();
        assert_eq!(idx, Some(1));
        assert_eq!(by, Some("descriptor"));
        let (idx, by) = select_method_index(&parsed, None, None, Some(20)).unwrap();
        assert!(idx.is_none());
        assert!(by.is_none());
        let (idx, by) = select_method_index(&parsed, Some("main"), None, Some(20)).unwrap();
        assert_eq!(idx, Some(1));
        assert_eq!(by, Some("line"));
        assert_eq!(
            select_method_index(&parsed, Some("missing"), None, None)
                .unwrap_err()
                .code,
            "method_not_found"
        );
    }

    #[test]
    fn decodes_switch_and_wide_instructions() {
        let cp = vec![CpEntry::Unusable];
        // tableswitch at offset 0: opcode, pad 3, default=16, low=0, high=1, targets 8, 4
        let tableswitch = [
            0xaa, 0, 0, 0, // padding to 4-byte boundary
            0, 0, 0, 16, // default +16 => offset 16
            0, 0, 0, 0, // low
            0, 0, 0, 1, // high
            0, 0, 0, 8, // case 0 -> 8
            0, 0, 0, 4, // case 1 -> 4
            0xb1, // return (at offset 24? actually table ends at 24)
        ];
        let result = disassemble(&tableswitch, &cp, &[], &[]).unwrap();
        assert_eq!(result[0].mnemonic, "tableswitch");
        assert_eq!(result[0].branch_target, Some(16));
        assert_eq!(result[0].switch_targets, vec![8, 4]);
        assert!(result[0].comment.as_deref().unwrap().contains("0: 8"));
        assert_eq!(result.len(), 2);
        assert_eq!(result[1].mnemonic, "return");

        let wide = [0xc4, 0x84, 0x01, 0x2c, 0x00, 0x05, 0xb1];
        let result = disassemble(&wide, &cp, &[], &[]).unwrap();
        assert_eq!(result[0].mnemonic, "iinc");
        assert_eq!(result[0].operands, "300, 5");
        assert_eq!(result[0].bytes, "c4 84 01 2c 00 05");
        assert_eq!(result[1].mnemonic, "return");
    }

    #[test]
    fn rejects_invalid_class_and_names() {
        assert!(parse_class_file(&[0, 1, 2, 3]).is_err());
        assert!(validate_internal_class_name("../evil").is_err());
        assert!(validate_internal_class_name("java.lang.String").is_ok());
        assert_eq!(
            validate_internal_class_name(" java.lang.String ").unwrap(),
            "java/lang/String"
        );
    }

    #[test]
    fn resolves_class_from_classpath_dir() {
        let dir = std::env::temp_dir().join(format!(
            "xmc_perf_bytecode_{}_{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        let class_dir = dir.join("com").join("example");
        fs::create_dir_all(&class_dir).unwrap();
        fs::write(class_dir.join("Demo.class"), sample_class_bytes()).unwrap();
        let args = serde_json::json!({
            "className": "com.example.Demo",
            "methodName": "add",
            "lineNumber": 10,
            "startCommand": format!("java -cp \"{}\" com.example.Main", dir.to_string_lossy()),
        });
        let value = read_bytecode(&args).expect("bytecode should resolve from classpath dir");
        assert_eq!(value["classInfo"]["className"], "com.example.Demo");
        assert_eq!(value["classInfo"]["originKind"], "classpathDir");
        assert_eq!(value["matchedBy"], "line");
        assert_eq!(value["selectedMethod"]["name"], "add");
        assert_eq!(value["selectedMethod"]["instructions"][0]["mnemonic"], "iload_1");
        let _ = fs::remove_dir_all(&dir);
    }
}
