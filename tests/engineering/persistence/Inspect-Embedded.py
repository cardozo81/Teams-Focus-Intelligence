"""Inspeção estática do único DLL embarcado; sem imports externos ou execução do DLL."""
import hashlib
import io
import pathlib
import struct
import sys
import zipfile

ZIP_SHA3 = "c2d09c8babb9399277055c057c97a53f1ffd7c5f11d0c1f2118ffdfa39f2daa4"
ZIP_SHA256 = "f436f53ad8f965af43f3817b42c99c0689e6787f6b7ace208fe38dab7ffc4971"
DLL_SHA256 = "4b59d3cded9dc1608544160f3b4b10ac974c6ac0d6ffc23064e5f4c8dbd05aea"
REQUIRED = {
    "sqlite3_libversion_number", "sqlite3_open_v2", "sqlite3_close",
    "sqlite3_errmsg16", "sqlite3_prepare16_v2", "sqlite3_step",
    "sqlite3_finalize", "sqlite3_get_autocommit", "sqlite3_bind_parameter_count",
    "sqlite3_bind_parameter_name", "sqlite3_bind_null", "sqlite3_bind_int64",
    "sqlite3_bind_double", "sqlite3_bind_text16", "sqlite3_column_count",
    "sqlite3_column_name16", "sqlite3_column_type", "sqlite3_column_int64",
    "sqlite3_column_double", "sqlite3_column_text16", "sqlite3_column_bytes16",
}
# Só bibliotecas integrantes do Windows; não aceitar VC redistributable por presunção.
SYSTEM = {
    "kernel32.dll", "kernelbase.dll", "ntdll.dll", "advapi32.dll", "msvcrt.dll",
    "ucrtbase.dll", "user32.dll", "bcrypt.dll", "crypt32.dll", "ole32.dll",
    "shell32.dll", "ws2_32.dll", "secur32.dll", "version.dll", "shlwapi.dll",
    "rpcrt4.dll", "normaliz.dll",
}


class PE:
    def __init__(self, data):
        self.data = data
        if data[:2] != b"MZ":
            raise ValueError("MZ invalido")
        p = self.unpack("<I", 0x3C)[0]
        if data[p:p+4] != b"PE\0\0":
            raise ValueError("PE invalido")
        machine, nsec, _, _, _, optional_size, flags = self.unpack("<HHIIIHH", p+4)
        if machine != 0x8664 or not flags & 0x2000 or not 0 < nsec <= 96:
            raise ValueError("Exige DLL AMD64")
        opt = p+24
        if optional_size < 112 or self.unpack("<H", opt)[0] != 0x20B:
            raise ValueError("Exige PE32+")
        self.dirs = []
        count = self.unpack("<I", opt+108)[0]
        if count > (optional_size-112)//8 or count < 2:
            raise ValueError("Diretorios PE invalidos")
        for i in range(count):
            self.dirs.append(self.unpack("<II", opt+112+i*8))
        self.sections = []
        for i in range(nsec):
            o = opt+optional_size+i*40
            _, va, raw_size, raw_offset = self.unpack("<IIII", o+8)
            if raw_offset+raw_size > len(data):
                raise ValueError("Secao fora do arquivo")
            self.sections.append((va, raw_size, raw_offset))

    def unpack(self, fmt, offset):
        if offset < 0 or offset+struct.calcsize(fmt) > len(self.data):
            raise ValueError("Leitura PE fora do arquivo")
        return struct.unpack_from(fmt, self.data, offset)

    def rva(self, address, size=1):
        candidates = [raw+address-va for va, length, raw in self.sections
                      if va <= address and address+size <= va+length]
        if len(candidates) != 1:
            raise ValueError("RVA PE invalido ou ambiguo")
        return candidates[0]

    def string(self, address):
        pos = self.rva(address)
        end = self.data.find(b"\0", pos, min(pos+512, len(self.data)))
        if end < 0:
            raise ValueError("String PE invalida")
        self.rva(address, end-pos+1)
        return self.data[pos:end].decode("ascii")

    def directory(self, index):
        return self.dirs[index] if index < len(self.dirs) else (0, 0)

    def imports(self, delay=False):
        address, size = self.directory(13 if delay else 1)
        if not address and not size:
            return set()
        stride = 32 if delay else 20
        if not address or size < stride:
            raise ValueError("Diretorio de imports invalido")
        result = set()
        for i in range(size//stride):
            fields = self.unpack("<8I" if delay else "<5I",
                                 self.rva(address+i*stride, stride))
            if not any(fields):
                return result
            if delay and fields[0] != 1:
                raise ValueError("Delay-import nao expresso em RVA")
            name = self.string(fields[1] if delay else fields[3]).lower()
            if not name.endswith(".dll") or any(c in name for c in "/\\:"):
                raise ValueError("Nome de import invalido")
            result.add(name)
        raise ValueError("Tabela de imports sem terminador")

    def exports(self):
        address, size = self.directory(0)
        if not address or size < 40:
            raise ValueError("Diretorio de exports ausente")
        nf, nn, functions, names, ordinals = self.unpack("<5I", self.rva(address,40)+20)
        if not 0 < nn <= nf <= 20000:
            raise ValueError("Contagem de exports invalida")
        fp, np, op = self.rva(functions,nf*4), self.rva(names,nn*4), self.rva(ordinals,nn*2)
        result = set()
        for i in range(nn):
            name = self.string(self.unpack("<I", np+i*4)[0])
            ordinal = self.unpack("<H", op+i*2)[0]
            if ordinal >= nf:
                raise ValueError("Ordinal invalido")
            target = self.unpack("<I", fp+ordinal*4)[0]
            if target and not address <= target < address+size:
                result.add(name)
        return result


def inspect(path, system32):
    data = path.read_bytes()
    if hashlib.sha3_256(data).hexdigest() != ZIP_SHA3 or hashlib.sha256(data).hexdigest() != ZIP_SHA256:
        raise ValueError("ZIP difere do pacote previamente autenticado")
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        entries = [i for i in archive.infolist() if i.filename == "sqlite3.dll"]
        if len(entries) != 1 or entries[0].file_size != 3519488:
            raise ValueError("Entrada sqlite3.dll divergente")
        dll = archive.read(entries[0])
    if hashlib.sha256(dll).hexdigest() != DLL_SHA256:
        raise ValueError("DLL difere dos bytes autenticados")
    pe = PE(dll)
    normal, delay = pe.imports(), pe.imports(True)
    print("IMPORTS_NORMAL:", ", ".join(sorted(normal)), flush=True)
    print("IMPORTS_DELAY:", ", ".join(sorted(delay)) or "(nenhum)", flush=True)
    for name in sorted(normal | delay):
        if name.startswith(("api-ms-win-crt-", "api-ms-win-core-", "ext-ms-win-")):
            # API sets são contratos do loader; não são arquivos necessariamente presentes.
            continue
        if name not in SYSTEM:
            raise ValueError("Import fora da lista de componentes Windows: "+name)
        if not (system32 / name).is_file():
            raise ValueError("Componente Windows ausente: "+name)
    if pe.directory(14) != (0, 0):
        raise ValueError("DLL nativo contem diretorio CLR")
    missing = REQUIRED - pe.exports()
    if missing:
        raise ValueError("APIs ausentes ou encaminhadas: "+", ".join(sorted(missing)))
    print("APIS_REQUIRED_OK:", len(REQUIRED))
    print("DLL_SHA256:", DLL_SHA256)
    print("EMBEDDED_STATIC_OK")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("Uso: Inspect-Embedded.py ZIP System32")
    try:
        inspect(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
    except (ValueError, OSError, struct.error, zipfile.BadZipFile) as exc:
        raise SystemExit("INSPECAO BLOQUEADA: "+str(exc)) from exc
