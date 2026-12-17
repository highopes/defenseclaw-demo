#!/usr/bin/env python3
"""Write a header-only GGUF file for the DefenseClaw AI discovery demo.

The file has valid GGUF v3 metadata (architecture, name, quantization...) but no
tensors, so it is not a usable model. DefenseClaw reads only the GGUF header to
inventory local models, which is exactly what the demo shows.

The default location is the llama.cpp model cache (~/.cache/llama.cpp), one of the
known model stores that AI discovery scans first.

Usage: python3 make-demo-gguf.py [output path]
"""
import os
import struct
import sys

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser(
    "~/.cache/llama.cpp/defenseclaw-demo-tiny.Q4_K_M.gguf")
U32, STR = 4, 8
META = [
    ("general.architecture", STR, "llama"),
    ("general.type", STR, "model"),
    ("general.name", STR, "DefenseClaw Demo Tiny"),
    ("general.basename", STR, "defenseclaw-demo-tiny"),
    ("general.size_label", STR, "1M"),
    ("general.organization", STR, "DefenseClaw Demo"),
    ("general.description", STR, "Header-only GGUF for the DefenseClaw AI discovery demo. Contains no weights."),
    ("general.license", STR, "apache-2.0"),
    ("general.file_type", U32, 15),            # MOSTLY_Q4_K_M
    ("general.quantization_version", U32, 2),
    ("llama.context_length", U32, 2048),
]


def gguf_str(s):
    b = s.encode("utf-8")
    return struct.pack("<Q", len(b)) + b


def main():
    data = b"GGUF" + struct.pack("<I", 3) + struct.pack("<Q", 0) + struct.pack("<Q", len(META))
    for key, typ, val in META:
        data += gguf_str(key) + struct.pack("<I", typ)
        data += gguf_str(val) if typ == STR else struct.pack("<I", val)
    data += b"\0" * (32 - len(data) % 32)      # default GGUF alignment
    data += b"\0" * (1024 * 1024)              # 1 MiB of padding, so it looks like a (very) small model file
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "wb") as fh:
        fh.write(data)
    print("wrote %s (%d bytes, header-only GGUF v3, %d metadata keys)" % (OUT, len(data), len(META)))


if __name__ == "__main__":
    main()
