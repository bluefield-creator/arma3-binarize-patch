import argparse
import hashlib
import struct
import sys

ORIGINAL_SHA256 = "a1c69cd60bd9676ff51bb3c94d3193363d671f7f7cf7b62fd9260b10a8c52d81"
CODE_SECTION_NAME = b".bvtext\x00"
STATE_SECTION_NAME = b".bvdata\x00"
CODE_CHARACTERISTICS = 0x60000020
STATE_CHARACTERISTICS = 0xC0000080
SECTION_HEADER_SIZE = 40
SECURITY_DIRECTORY_INDEX = 4

PATCH_SITES = (
    (0x15AE337, bytes.fromhex("488b472833")),
    (0x15AE6DF, bytes.fromhex("4983c70cff")),
    (0x15ADEC0, bytes.fromhex("488bc444894820")),
    (0x11A8456, bytes.fromhex("33f689b5e8030000")),
    (0x11A84C5, bytes.fromhex("486346104533c0")),
    (0x159C58A, bytes.fromhex("498dbe60010000")),
    (0x159C975, bytes.fromhex("4c8965284889b5b80000004c896da8")),
    (0x159CD47, bytes.fromhex("488b4318ffc7")),
    (0x15933F5, bytes.fromhex("8b4d97418bde")),
)


def align_up(value, alignment):
    return (value + alignment - 1) // alignment * alignment


class PortableExecutable:
    def __init__(self, data):
        self.data = data
        self.pe_offset = struct.unpack_from("<I", data, 0x3C)[0]
        if data[self.pe_offset:self.pe_offset + 4] != b"PE\x00\x00":
            raise ValueError("not a PE file")
        self.file_header = self.pe_offset + 4
        self.optional_header = self.file_header + 20
        if struct.unpack_from("<H", data, self.optional_header)[0] != 0x20B:
            raise ValueError("not a PE32+ image")
        optional_size = struct.unpack_from("<H", data, self.file_header + 16)[0]
        self.section_table = self.optional_header + optional_size

    def field(self, format_text, offset):
        return struct.unpack_from(format_text, self.data, offset)[0]

    def set_field(self, format_text, offset, value):
        struct.pack_into(format_text, self.data, offset, value)

    @property
    def section_count(self):
        return self.field("<H", self.file_header + 2)

    @property
    def image_base(self):
        return self.field("<Q", self.optional_header + 24)

    @property
    def section_alignment(self):
        return self.field("<I", self.optional_header + 32)

    @property
    def file_alignment(self):
        return self.field("<I", self.optional_header + 36)

    @property
    def size_of_image_offset(self):
        return self.optional_header + 56

    @property
    def size_of_headers(self):
        return self.field("<I", self.optional_header + 60)

    def data_directory_offset(self, index):
        return self.optional_header + 112 + index * 8

    def sections(self):
        for index in range(self.section_count):
            entry = self.section_table + index * SECTION_HEADER_SIZE
            name, virtual_size, virtual_address, raw_size, raw_offset = struct.unpack_from("<8sIIII", self.data, entry)
            yield name, virtual_size, virtual_address, raw_size, raw_offset

    def rva_to_offset(self, rva):
        for _, virtual_size, virtual_address, raw_size, raw_offset in self.sections():
            if virtual_address <= rva < virtual_address + min(virtual_size, raw_size):
                return raw_offset + rva - virtual_address
        raise ValueError(f"rva {rva:#x} has no file data")

    def add_section(self, name, virtual_address, virtual_size, raw_offset, raw_size, characteristics):
        header_offset = self.section_table + self.section_count * SECTION_HEADER_SIZE
        if header_offset + SECTION_HEADER_SIZE > self.size_of_headers:
            raise ValueError("no room for another section header")
        if any(self.data[header_offset:header_offset + SECTION_HEADER_SIZE]):
            raise ValueError("section header slot is not empty")
        struct.pack_into(
            "<8sIIIIIIHHI",
            self.data,
            header_offset,
            name,
            virtual_size,
            virtual_address,
            raw_size,
            raw_offset,
            0,
            0,
            0,
            0,
            characteristics,
        )
        self.set_field("<H", self.file_header + 2, self.section_count + 1)


def read_patch_table(stub):
    code_rva, state_offset, state_size, entry_count = struct.unpack_from("<4I", stub, 0)
    if entry_count != len(PATCH_SITES):
        raise ValueError(f"code has {entry_count} entry points but {len(PATCH_SITES)} patch sites are known")
    entry_offsets = struct.unpack_from(f"<{entry_count}I", stub, 16)
    return code_rva, entry_offsets, state_offset, state_size


def write_jump(image, rva, target_rva, expected):
    offset = image.rva_to_offset(rva)
    actual = bytes(image.data[offset:offset + len(expected)])
    if actual != expected:
        raise ValueError(f"unexpected bytes at rva {rva:#x}: {actual.hex()} instead of {expected.hex()}")
    displacement = target_rva - (rva + 5)
    image.data[offset] = 0xE9
    struct.pack_into("<i", image.data, offset + 1, displacement)
    for padding in range(offset + 5, offset + len(expected)):
        image.data[padding] = 0xCC


def patch(original, stub):
    if hashlib.sha256(original).hexdigest() != ORIGINAL_SHA256:
        raise ValueError("input is not the expected binarize_x64.exe build")
    image = PortableExecutable(bytearray(original))
    expected_code_rva, entry_offsets, state_offset, state_size = read_patch_table(stub)
    if len(stub) != state_offset:
        raise ValueError(f"code image is {len(stub):#x} bytes but state starts at {state_offset:#x}")

    code_rva = image.field("<I", image.size_of_image_offset)
    if code_rva != expected_code_rva:
        raise ValueError(f"code assembled for rva {expected_code_rva:#x} but the image ends at {code_rva:#x}")
    state_rva = code_rva + align_up(len(stub), image.section_alignment)
    if state_rva - code_rva != state_offset:
        raise ValueError("state section does not follow the code section")

    security = image.data_directory_offset(SECURITY_DIRECTORY_INDEX)
    certificate_offset, certificate_size = struct.unpack_from("<II", image.data, security)
    if certificate_size and certificate_offset + certificate_size == len(image.data):
        del image.data[certificate_offset:]
    struct.pack_into("<II", image.data, security, 0, 0)

    raw_offset = align_up(len(image.data), image.file_alignment)
    raw_size = align_up(len(stub), image.file_alignment)
    image.data.extend(b"\x00" * (raw_offset - len(image.data)))
    image.data.extend(stub)
    image.data.extend(b"\x00" * (raw_size - len(stub)))

    image.add_section(CODE_SECTION_NAME, code_rva, len(stub), raw_offset, raw_size, CODE_CHARACTERISTICS)
    image.add_section(STATE_SECTION_NAME, state_rva, state_size, 0, 0, STATE_CHARACTERISTICS)
    image.set_field("<I", image.size_of_image_offset, state_rva + align_up(state_size, image.section_alignment))

    for (rva, expected), entry_offset in zip(PATCH_SITES, entry_offsets):
        write_jump(image, rva, code_rva + entry_offset, expected)
    return bytes(image.data), code_rva


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("input")
    parser.add_argument("stub")
    parser.add_argument("output")
    arguments = parser.parse_args()
    if arguments.input == arguments.output:
        sys.exit("refusing to overwrite the input")
    original = open(arguments.input, "rb").read()
    stub = open(arguments.stub, "rb").read()
    patched, code_rva = patch(original, stub)
    open(arguments.output, "wb").write(patched)
    print(f"code at rva {code_rva:#x}, {len(patched)} bytes written to {arguments.output}")


if __name__ == "__main__":
    main()
