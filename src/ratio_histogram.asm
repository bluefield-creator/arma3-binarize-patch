%define RATIO_SCAN IMAGE(0x1415933fb)
%define RATIO_FOUND IMAGE(0x14159351d)
%define RATIO_MISSING IMAGE(0x14159343e)

%define FRAME_RATIO_DATA -0x71
%define FRAME_RATIO_COUNT -0x69

%define RATIO_TABLE_BITS 21
%define RATIO_TABLE_SLOTS (1 << RATIO_TABLE_BITS)
%define RATIO_TABLE_MASK (RATIO_TABLE_SLOTS - 1)
%define RATIO_ENTRY_LIMIT (RATIO_TABLE_SLOTS / 2)
%define RATIO_HASH_MULTIPLIER 0x9e3779b1

%define FLOAT_ABSOLUTE_MASK 0x7fffffff
%define FLOAT_EXPONENT_MASK 0x7f800000
%define FLOAT_INFINITY 0x7f800000

%macro ratio_key 2
    mov %2, %1
    and %2, FLOAT_ABSOLUTE_MASK
    cmp %2, FLOAT_INFINITY
    ja .unsupported
    test %2, %2
    jz %%zero
    test %2, FLOAT_EXPONENT_MASK
    jz .unsupported
    jmp %%done
%%zero:
    xor %1, %1
%%done:
%endmacro

%macro ratio_slot 2
    imul %2, %1, RATIO_HASH_MULTIPLIER
    shr %2, 32 - RATIO_TABLE_BITS
%endmacro

section .text

ratio_lookup:
    mov ecx, [rbp + FRAME_RATIO_COUNT]
    mov ebx, r14d
    test r14, r14
    jnz .scan
    lea r11, [rel ratio_state]
    mov eax, [abs gs:TEB_THREAD_ID]
    cmp [r11 + ratio_owner - ratio_state], eax
    je .owned
    mov r8d, eax
    xor eax, eax
    lock cmpxchg [r11 + ratio_owner - ratio_state], r8d
    jne .scan
.owned:
    test ecx, ecx
    jz .reset
    cmp ecx, [r11 + ratio_synced - ratio_state]
    jae .synced_or_valid
.reset:
    mov eax, [r11 + ratio_generation - ratio_state]
    inc eax
    jnz .store_generation
    mov eax, 1
.store_generation:
    mov [r11 + ratio_generation - ratio_state], eax
    mov dword [r11 + ratio_synced - ratio_state], 0
    mov dword [r11 + ratio_invalid - ratio_state], 0
.synced_or_valid:
    cmp dword [r11 + ratio_invalid - ratio_state], 0
    jne .scan
    cmp ecx, RATIO_ENTRY_LIMIT
    jae .unsupported
    mov rdx, [rbp + FRAME_RATIO_DATA]
    mov r10d, [r11 + ratio_generation - ratio_state]
    mov r8d, [r11 + ratio_synced - ratio_state]
.sync:
    cmp r8d, ecx
    jae .synced
    mov eax, [rdx + r8 * 8]
    ratio_key eax, r9d
    ratio_slot eax, r9d
.sync_probe:
    cmp [r11 + r9 * 4 + ratio_slot_generation - ratio_state], r10d
    jne .sync_insert
    cmp [r11 + r9 * 4 + ratio_slot_key - ratio_state], eax
    je .sync_next
    inc r9d
    and r9d, RATIO_TABLE_MASK
    jmp .sync_probe
.sync_insert:
    mov [r11 + r9 * 4 + ratio_slot_generation - ratio_state], r10d
    mov [r11 + r9 * 4 + ratio_slot_key - ratio_state], eax
    mov [r11 + r9 * 4 + ratio_slot_index - ratio_state], r8d
.sync_next:
    inc r8d
    jmp .sync
.synced:
    mov [r11 + ratio_synced - ratio_state], ecx
    movd eax, xmm6
    ratio_key eax, r9d
    ratio_slot eax, r9d
.probe:
    cmp [r11 + r9 * 4 + ratio_slot_generation - ratio_state], r10d
    jne .missing
    cmp [r11 + r9 * 4 + ratio_slot_key - ratio_state], eax
    je .found
    inc r9d
    and r9d, RATIO_TABLE_MASK
    jmp .probe
.found:
    mov ebx, [r11 + r9 * 4 + ratio_slot_index - ratio_state]
    mov edi, ebx
    jmp RATIO_FOUND
.missing:
    mov ebx, ecx
    mov edi, ecx
    jmp RATIO_MISSING
.unsupported:
    lea r11, [rel ratio_state]
    mov dword [r11 + ratio_invalid - ratio_state], 1
    mov ecx, [rbp + FRAME_RATIO_COUNT]
    mov ebx, r14d
.scan:
    jmp RATIO_SCAN

section .bss nobits
    alignb 64
ratio_state:
ratio_owner: resd 1
ratio_generation: resd 1
ratio_synced: resd 1
ratio_invalid: resd 1
    alignb 64
ratio_slot_generation: resd RATIO_TABLE_SLOTS
ratio_slot_key: resd RATIO_TABLE_SLOTS
ratio_slot_index: resd RATIO_TABLE_SLOTS
