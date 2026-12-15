BITS 64
default rel

%define IMAGE_BASE 0x140000000
%define CODE_RVA 0x2648000
%define STATE_RVA 0x2649000
ORG IMAGE_BASE + CODE_RVA
%define IMAGE(address) ($$ + (address) - (IMAGE_BASE + CODE_RVA))

%define TEB_THREAD_ID 0x48

section .text

patch_table:
    dd CODE_RVA
    dd state_start - $$
    dd state_end - state_start
    dd (patch_table_end - patch_entries) / 4
patch_entries:
    dd search_start - $$
    dd search_next - $$
    dd add_vertex_entry - $$
    dd section_reset - $$
    dd section_face_lookup - $$
    dd shadow_build - $$
    dd shadow_walk_start - $$
    dd shadow_walk_next - $$
    dd ratio_lookup - $$
patch_table_end:

section .bss nobits
state_start:

%include "vertex_index.asm"
%include "section_faces.asm"
%include "shadow_edges.asm"
%include "ratio_histogram.asm"

section .text
code_end:
    times (STATE_RVA - CODE_RVA) - (code_end - $$) db 0xcc

section .bss nobits
state_end:
