"""Adapt the pinned JDK 25 BSD port for iOS Zero, without executable heap pages."""
from pathlib import Path

root = Path("src/hotspot")
def replace(file, before, after):
    path = root / file
    src = path.read_text()
    if src.count(before) != 1:
        raise ValueError(f"{path}: expected one {before!r}")
    path.write_text(src.replace(before, after))

# Zero never switches between emitting and executing native instructions.
# Keep the existing thread bookkeeping but avoid the macOS-only API.
replace("os_cpu/bsd_zero/os_bsd_zero.cpp",
        "pthread_jit_write_protect_np(mode == WXExec);", "(void)mode;")
bsd = "os/bsd/os_bsd.cpp"
replace(bsd, "exec ? PROT_READ|PROT_WRITE|PROT_EXEC : PROT_READ|PROT_WRITE;", "PROT_READ|PROT_WRITE;")
replace(bsd, "MACOS_ONLY(| (exec ? MAP_JIT : 0));", ";")
replace(bsd, "case MEM_PROT_RWX:  p = PROT_READ|PROT_WRITE|PROT_EXEC;",
        "case MEM_PROT_RWX:  p = PROT_READ|PROT_WRITE;")
