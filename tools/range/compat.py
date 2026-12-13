"""Prepare a separate art donor for Lune. Requires zstandard and lz4."""
import struct
import sys
from pathlib import Path
import lz4.block
import zstandard

def prepare(data):
    if not data.startswith(b"<roblox!") or len(data) < 32:
        raise ValueError("Expected a binary Roblox place")
    result = bytearray(data[:32])
    pos = 32
    while pos < len(data):
        tag, compressed, length, _ = struct.unpack_from("<4sIII", data, pos)
        end = pos + 16 + (compressed or length)
        chunk = data[pos+16:end]
        if end > len(data):
            raise ValueError("Truncated chunk")
        if tag == b"PROP":
            if compressed:
                if chunk.startswith(b"\x28\xb5\x2f\xfd"):
                    chunk = zstandard.ZstdDecompressor().decompress(chunk)
                else:
                    chunk = lz4.block.decompress(chunk, uncompressed_size=length)
            if chunk[4:12] == b"\x04\x00\x00\x00Tags":
                if chunk[12] != 28 or any(chunk[13:]) or (len(chunk)-13) % 4:
                    raise ValueError("Cannot remove populated or unfamiliar Tags")
                pos = end
                continue
        result.extend(data[pos:end])
        pos = end
    return result

if __name__ == "__main__":
    donor = prepare(Path(sys.argv[1]).read_bytes())
    with Path(sys.argv[2]).open("xb") as output:
        output.write(donor)
