BITS 64
default rel

%define IMAGE_BASE 0x140000000
%define CODE_RVA 0x2648000
%define STATE_RVA 0x2649000
ORG IMAGE_BASE + CODE_RVA
%define IMAGE(address) ($$ + (address) - (IMAGE_BASE + CODE_RVA))

%define MAX_INDICES 0x100000

%define ADD_VERTEX_BODY IMAGE(0x1415adec7)
%define SEARCH_LOOP_HEAD IMAGE(0x1415ae376)
%define SEARCH_MISS IMAGE(0x1415ae6fb)
%define APPEND_VERTEX IMAGE(0x1415ae703)
%define NORMAL_SCALE_CONSTANT IMAGE(0x141a5e5fc)
%define UV_SCALE_CONSTANT IMAGE(0x141bb8db4)
%define UV_OFFSET_CONSTANT IMAGE(0x14193d55c)

%define VERTEX_TABLE 0x28
%define VERTEX_COUNT 0x18
%define VECTOR_DATA 0
%define VECTOR_SIZE 8
%define LOOP_LIMIT 0x30
%define LOOP_NORMAL_OFFSET 0x128

%define BUCKET_MODE -1
%define END_OF_BUCKET -1

section .text

patch_table:
    dd CODE_RVA
    dd search_start - $$
    dd search_next - $$
    dd add_vertex_entry - $$
    dd state_start - $$
    dd state_end - state_start

search_start:
    mov rax, [rdi + VERTEX_TABLE]
    mov ecx, [rax + VERTEX_COUNT]
    test ecx, ecx
    jle .append
    test r14, r14
    jz .linear
    cmp ecx, MAX_INDICES
    jae .linear
    cmp [r14 + VECTOR_SIZE], ecx
    jne .linear
    cmp ebp, ecx
    jae .linear
    mov r8, [r14 + VECTOR_DATA]
    lea r11, [rel state_start]
    cmp rdi, [r11 + cached_shape - state_start]
    jne .reset
    cmp rax, [r11 + cached_table - state_start]
    jne .reset
    mov r9d, [r11 + synced_count - state_start]
    cmp ecx, r9d
    jae .sync
.reset:
    mov ebx, [r11 + generation - state_start]
    inc ebx
    jnz .store_generation
    mov ebx, 1
.store_generation:
    mov [r11 + generation - state_start], ebx
    mov [r11 + cached_shape - state_start], rdi
    mov [r11 + cached_table - state_start], rax
    xor r9d, r9d
.sync:
    mov ebx, [r11 + generation - state_start]
.sync_loop:
    cmp r9d, ecx
    jae .sync_done
    movsxd rax, dword [r8 + r9 * 4]
    test eax, eax
    js .sync_next
    cmp eax, MAX_INDICES
    jae .sync_next
    mov dword [r11 + r9 * 4 + next_in_bucket - state_start], END_OF_BUCKET
    mov [r11 + r9 * 4 + vertex_generation - state_start], ebx
    cmp [r11 + rax * 4 + bucket_generation - state_start], ebx
    jne .sync_first
    mov edx, [r11 + rax * 4 + bucket_tail - state_start]
    mov [r11 + rdx * 4 + next_in_bucket - state_start], r9d
    mov [r11 + rax * 4 + bucket_tail - state_start], r9d
    jmp .sync_next
.sync_first:
    mov [r11 + rax * 4 + bucket_head - state_start], r9d
    mov [r11 + rax * 4 + bucket_tail - state_start], r9d
    mov [r11 + rax * 4 + bucket_generation - state_start], ebx
.sync_next:
    inc r9d
    jmp .sync_loop
.sync_done:
    mov [r11 + synced_count - state_start], ecx
    cmp [r11 + rbp * 4 + vertex_generation - state_start], ebx
    je .walk
    cmp [r8 + rbp * 4], ebp
    jne .linear
    mov [r11 + rbp * 4 + vertex_generation - state_start], ebx
    cmp [r11 + rbp * 4 + bucket_generation - state_start], ebx
    jne .own_first
    mov edx, [r11 + rbp * 4 + bucket_head - state_start]
    mov [r11 + rbp * 4 + next_in_bucket - state_start], edx
    mov [r11 + rbp * 4 + bucket_head - state_start], ebp
    jmp .walk
.own_first:
    mov dword [r11 + rbp * 4 + next_in_bucket - state_start], END_OF_BUCKET
    mov [r11 + rbp * 4 + bucket_head - state_start], ebp
    mov [r11 + rbp * 4 + bucket_tail - state_start], ebp
    mov [r11 + rbp * 4 + bucket_generation - state_start], ebx
.walk:
    cmp [r11 + rbp * 4 + bucket_generation - state_start], ebx
    jne .miss
    mov ebx, [r11 + rbp * 4 + bucket_head - state_start]
    mov r12d, ebx
    imul r15d, ebx, 12
    mov [rsp + LOOP_NORMAL_OFFSET], r15
    mov qword [rsp + LOOP_LIMIT], BUCKET_MODE
    jmp .constants
.linear:
    xor ebx, ebx
    xor r12d, r12d
    xor r15d, r15d
    mov [rsp + LOOP_LIMIT], rcx
    mov [rsp + LOOP_NORMAL_OFFSET], r15
.constants:
    movss xmm12, [rel NORMAL_SCALE_CONSTANT]
    movss xmm7, [rel UV_SCALE_CONSTANT]
    movss xmm8, [rel UV_OFFSET_CONSTANT]
    jmp SEARCH_LOOP_HEAD
.miss:
    jmp SEARCH_MISS
.append:
    jmp APPEND_VERTEX

search_next:
    cmp qword [rsp + LOOP_LIMIT], 0
    jl .bucket
    add r15, 12
    inc ebx
    inc r12
    mov [rsp + LOOP_NORMAL_OFFSET], r15
    cmp r12, [rsp + LOOP_LIMIT]
    jl SEARCH_LOOP_HEAD
    jmp SEARCH_MISS
.bucket:
    lea r11, [rel state_start]
    mov eax, [r11 + rbx * 4 + next_in_bucket - state_start]
    test eax, eax
    js .end
    mov ebx, eax
    mov r12d, eax
    imul r15d, eax, 12
    mov [rsp + LOOP_NORMAL_OFFSET], r15
    jmp SEARCH_LOOP_HEAD
.end:
    jmp SEARCH_MISS

add_vertex_entry:
    mov rax, [rcx + VERTEX_TABLE]
    test rax, rax
    jz .body
    cmp dword [rax + VERTEX_COUNT], 0
    jne .body
    mov qword [rel cached_shape], 0
.body:
    mov rax, rsp
    mov [rax + 0x20], r9d
    jmp ADD_VERTEX_BODY

code_end:
    times (STATE_RVA - CODE_RVA) - (code_end - $$) db 0xcc

section .bss nobits
state_start:
cached_shape: resq 1
cached_table: resq 1
synced_count: resd 1
generation: resd 1
    alignb 64
bucket_head: resd MAX_INDICES
bucket_tail: resd MAX_INDICES
bucket_generation: resd MAX_INDICES
next_in_bucket: resd MAX_INDICES
vertex_generation: resd MAX_INDICES
state_end:
