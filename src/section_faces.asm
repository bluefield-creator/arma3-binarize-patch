%define SECTION_RESET_RESUME IMAGE(0x1411a845e)
%define SECTION_FACE_FOUND IMAGE(0x1411a8565)
%define SECTION_FACE_MISSING IMAGE(0x1411a84f8)

%define SELECTION_FACE_COUNT 0x10
%define SELECTION_FACE_DATA 0x18
%define FACE_OFFSET_MAP -0x78
%define SECTION_INDEX 0x3e8

%define FACE_SLOTS 16
%define FACE_CAPACITY 0x400000
%define FACE_OFFSET_LIMIT (FACE_CAPACITY * 4)

%define SLOT_OWNER 0
%define SLOT_GENERATION 4
%define SLOT_BUILT 8
%define SLOT_STAMPS 64
%define SLOT_SIZE (SLOT_STAMPS + FACE_CAPACITY * 4)

%macro find_face_slot 1
    mov r11d, [abs gs:TEB_THREAD_ID]
    lea r10, [rel face_slots]
    mov ecx, FACE_SLOTS
%%probe:
    cmp [r10 + SLOT_OWNER], r11d
    je %%found
    cmp dword [r10 + SLOT_OWNER], 0
    jne %%next
    xor eax, eax
    lock cmpxchg [r10 + SLOT_OWNER], r11d
    je %%found
%%next:
    add r10, SLOT_SIZE
    dec ecx
    jnz %%probe
    jmp %1
%%found:
%endmacro

section .text

section_reset:
    find_face_slot .resume
    mov eax, [r10 + SLOT_GENERATION]
    inc eax
    jnz .store
    mov eax, 1
.store:
    mov [r10 + SLOT_GENERATION], eax
.resume:
    xor esi, esi
    mov [rbp + SECTION_INDEX], esi
    jmp SECTION_RESET_RESUME

section_face_lookup:
    find_face_slot .scan
    mov eax, [r10 + SLOT_GENERATION]
    test eax, eax
    jz .scan
    cmp [r10 + SLOT_BUILT], eax
    je .lookup
    mov [r10 + SLOT_BUILT], eax
    movsxd r9, dword [rsi + SELECTION_FACE_COUNT]
    test r9d, r9d
    jle .lookup
    mov r8, [rsi + SELECTION_FACE_DATA]
    mov rcx, [rbp + FACE_OFFSET_MAP]
.build:
    movsxd rdx, dword [r8]
    mov edx, [rcx + rdx * 4]
    cmp edx, FACE_OFFSET_LIMIT
    jae .build_next
    test edx, 3
    jnz .build_next
    shr edx, 2
    mov [r10 + rdx * 4 + SLOT_STAMPS], eax
.build_next:
    add r8, 4
    dec r9
    jnz .build
.lookup:
    cmp edi, FACE_OFFSET_LIMIT
    jae .scan
    test edi, 3
    jnz .scan
    mov edx, edi
    shr edx, 2
    cmp [r10 + rdx * 4 + SLOT_STAMPS], eax
    je SECTION_FACE_FOUND
    jmp SECTION_FACE_MISSING
.scan:
    movsxd rax, dword [rsi + SELECTION_FACE_COUNT]
    xor r8d, r8d
    test eax, eax
    jle SECTION_FACE_MISSING
    mov r9, rax
    mov rax, [rsi + SELECTION_FACE_DATA]
.scan_next:
    movsxd rdx, dword [rax]
    mov rcx, [rbp + FACE_OFFSET_MAP]
    cmp [rcx + rdx * 4], edi
    je SECTION_FACE_FOUND
    inc r8
    add rax, 4
    cmp r8, r9
    jl .scan_next
    jmp SECTION_FACE_MISSING

section .bss nobits
    alignb 64
face_slots: resb FACE_SLOTS * SLOT_SIZE
