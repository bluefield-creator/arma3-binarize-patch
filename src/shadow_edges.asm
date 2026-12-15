%define SHADOW_BUILD_RESUME IMAGE(0x14159c591)
%define SHADOW_INNER_HEAD IMAGE(0x14159c984)
%define SHADOW_INNER_EXIT IMAGE(0x14159cd85)

%define SHAPE_FACES 0x108
%define SHAPE_FACE_FLAGS 0x160
%define SHAPE_FACE_FLAG_COUNT 0x168
%define SHAPE_POINT_MAP 0x1c0
%define SHAPE_POINT_MAP_SIZE 0x1c8
%define FACE_ARRAY_DATA 0x18
%define FACE_FLAGS_STRIDE 0x20
%define FACE_FLAGS_VALUE 0x10
%define SHADOW_SKIP_FLAGS 0x10400020
%define SHADOW_WARN_MASK 0x10000020
%define SHADOW_WARN_VALUE 0x20
%define TRIANGLE_BYTES 16

%define FRAME_FACE_DATA_END 0x30
%define FRAME_INNER_INDEX 0x48
%define FRAME_INNER_FLAGS_OFFSET 0x40
%define FRAME_INNER_FACE 0x28
%define FRAME_INNER_EDGE_BASE -0x58
%define FRAME_OUTER_VERTEX 0xb8

%define SHADOW_KEYS 0x100000
%define SHADOW_FACES 0x100000
%define SHADOW_NODES (SHADOW_FACES * 3)

%define WALK_SEQUENTIAL 0
%define WALK_CANDIDATES 1

section .text

shadow_build:
    mov r9d, esi
    push rbx
    push rsi
    push rdi
    push r12
    push r13
    push r15
    sub rsp, 16
    lea r11, [rel shadow_state]
    mov dword [r11 + shadow_valid - shadow_state], 0
    mov eax, [abs gs:TEB_THREAD_ID]
    cmp [r11 + shadow_owner - shadow_state], eax
    je .owned
    mov ecx, eax
    xor eax, eax
    lock cmpxchg [r11 + shadow_owner - shadow_state], ecx
    jne .done
.owned:
    mov rax, [r14 + SHAPE_FACES]
    test rax, rax
    jz .done
    mov r8, [rax + FACE_ARRAY_DATA]
    mov r10, [r14 + SHAPE_FACE_FLAGS]
    mov r12d, [r14 + SHAPE_FACE_FLAG_COUNT]
    mov rdi, [r14 + SHAPE_POINT_MAP]
    mov r13d, [r14 + SHAPE_POINT_MAP_SIZE]
    mov ebx, [r11 + shadow_generation - shadow_state]
    inc ebx
    jnz .store_generation
    mov ebx, 1
.store_generation:
    mov [r11 + shadow_generation - shadow_state], ebx
    xor esi, esi
    xor r15d, r15d
.face:
    mov eax, esi
    shl eax, 4
    cmp eax, r9d
    jae .faces_done
    cmp esi, SHADOW_FACES
    jae .done
    cmp esi, r12d
    jae .done
    cmp dword [r8 + rax], 3
    jne .done
    mov ecx, esi
    shl rcx, 5
    mov ecx, [r10 + rcx + FACE_FLAGS_VALUE]
    test ecx, SHADOW_SKIP_FLAGS
    jz .keys
    and ecx, SHADOW_WARN_MASK
    cmp ecx, SHADOW_WARN_VALUE
    je .done
    jmp .next_face
.keys:
    lea rdx, [r8 + rax + 4]
    mov ecx, [rdx]
    call .point_key
    jc .done
    mov [rsp], eax
    mov ecx, [rdx + 4]
    call .point_key
    jc .done
    mov [rsp + 4], eax
    mov ecx, [rdx + 8]
    call .point_key
    jc .done
    mov [rsp + 8], eax
    mov eax, [rsp]
    call .append
    mov eax, [rsp + 4]
    cmp eax, [rsp]
    je .third
    call .append
.third:
    mov eax, [rsp + 8]
    cmp eax, [rsp]
    je .next_face
    cmp eax, [rsp + 4]
    je .next_face
    call .append
.next_face:
    inc esi
    jmp .face
.faces_done:
    cmp eax, r9d
    jne .done
    mov [r11 + shadow_face_count - shadow_state], esi
    mov [r11 + shadow_data_end - shadow_state], r9d
    mov dword [r11 + shadow_valid - shadow_state], 1
.done:
    add rsp, 16
    pop r15
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbx
    lea rdi, [r14 + SHAPE_FACE_FLAGS]
    jmp SHADOW_BUILD_RESUME

.point_key:
    test r13d, r13d
    jz .identity_key
    cmp ecx, r13d
    jae .bad_key
    mov ecx, [rdi + rcx * 4]
.identity_key:
    cmp ecx, SHADOW_KEYS
    jae .bad_key
    mov eax, ecx
    clc
    ret
.bad_key:
    stc
    ret

.append:
    cmp r15d, SHADOW_NODES
    jae .append_full
    mov [r11 + r15 * 4 + shadow_node_face - shadow_state], esi
    mov dword [r11 + r15 * 4 + shadow_node_next - shadow_state], -1
    cmp [r11 + rax * 4 + shadow_key_generation - shadow_state], ebx
    jne .append_first
    mov ecx, [r11 + rax * 4 + shadow_key_tail - shadow_state]
    mov [r11 + rcx * 4 + shadow_node_next - shadow_state], r15d
    jmp .append_tail
.append_first:
    mov [r11 + rax * 4 + shadow_key_head - shadow_state], r15d
    mov [r11 + rax * 4 + shadow_key_generation - shadow_state], ebx
.append_tail:
    mov [r11 + rax * 4 + shadow_key_tail - shadow_state], r15d
    inc r15d
    ret
.append_full:
    add rsp, 8
    jmp .done

shadow_walk_start:
    mov [rbp + FRAME_OUTER_VERTEX], rsi
    lea r11, [rel shadow_state]
    mov dword [r11 + shadow_walk_mode - shadow_state], WALK_SEQUENTIAL
    cmp dword [r11 + shadow_valid - shadow_state], 0
    je .sequential
    mov eax, [abs gs:TEB_THREAD_ID]
    cmp [r11 + shadow_owner - shadow_state], eax
    jne .sequential
    mov ecx, [r14 + SHAPE_POINT_MAP_SIZE]
    mov eax, esi
    test ecx, ecx
    jz .key
    cmp esi, ecx
    jae .sequential
    mov rax, [r14 + SHAPE_POINT_MAP]
    mov eax, [rax + rsi * 4]
.key:
    cmp eax, SHADOW_KEYS
    jae .sequential
    mov dword [r11 + shadow_walk_mode - shadow_state], WALK_CANDIDATES
    mov ecx, [r11 + shadow_generation - shadow_state]
    cmp [r11 + rax * 4 + shadow_key_generation - shadow_state], ecx
    jne shadow_walk_exit
    mov eax, [r11 + rax * 4 + shadow_key_head - shadow_state]
    jmp shadow_walk_enter
.sequential:
    mov [rbp + FRAME_INNER_FACE], r12
    mov [rbp + FRAME_INNER_EDGE_BASE], r13
    jmp SHADOW_INNER_HEAD

shadow_walk_next:
    lea r11, [rel shadow_state]
    cmp dword [r11 + shadow_walk_mode - shadow_state], WALK_SEQUENTIAL
    jne .candidates
    mov rax, [rbx + FACE_ARRAY_DATA]
    inc edi
    mov rbx, [rbp + FRAME_INNER_FLAGS_OFFSET]
    inc r12
    movsxd rcx, r15d
    add rbx, FACE_FLAGS_STRIDE
    add r13, 3
    mov [rsp + FRAME_INNER_INDEX], edi
    mov [rbp + FRAME_INNER_FACE], r12
    mov [rbp + FRAME_INNER_FLAGS_OFFSET], rbx
    mov ecx, [rcx + rax]
    mov [rbp + FRAME_INNER_EDGE_BASE], r13
    lea r15d, [r15 + rcx * 4]
    add r15d, 4
    cmp r15d, [rsp + FRAME_FACE_DATA_END]
    jl SHADOW_INNER_HEAD
    jmp SHADOW_INNER_EXIT
.candidates:
    mov eax, [r11 + shadow_walk_node - shadow_state]
    mov eax, [r11 + rax * 4 + shadow_node_next - shadow_state]
    test eax, eax
    js shadow_walk_exit

shadow_walk_enter:
    mov [r11 + shadow_walk_node - shadow_state], eax
    mov edi, [r11 + rax * 4 + shadow_node_face - shadow_state]
    mov r12d, edi
    lea r13d, [rdi + rdi * 2]
    mov ebx, edi
    shl rbx, 5
    mov r15d, edi
    shl r15d, 4
    mov [rsp + FRAME_INNER_INDEX], edi
    mov [rbp + FRAME_INNER_FLAGS_OFFSET], rbx
    mov [rbp + FRAME_INNER_FACE], r12
    mov [rbp + FRAME_INNER_EDGE_BASE], r13
    jmp SHADOW_INNER_HEAD

shadow_walk_exit:
    mov edi, [r11 + shadow_face_count - shadow_state]
    mov r12d, edi
    lea r13d, [rdi + rdi * 2]
    mov ebx, edi
    shl rbx, 5
    mov r15d, [r11 + shadow_data_end - shadow_state]
    mov rax, [r14 + SHAPE_FACES]
    mov rax, [rax + FACE_ARRAY_DATA]
    mov ecx, 3
    mov [rsp + FRAME_INNER_INDEX], edi
    mov [rbp + FRAME_INNER_FACE], r12
    mov [rbp + FRAME_INNER_FLAGS_OFFSET], rbx
    mov [rbp + FRAME_INNER_EDGE_BASE], r13
    jmp SHADOW_INNER_EXIT

section .bss nobits
    alignb 64
shadow_state:
shadow_owner: resd 1
shadow_valid: resd 1
shadow_walk_mode: resd 1
shadow_walk_node: resd 1
shadow_face_count: resd 1
shadow_data_end: resd 1
shadow_generation: resd 1
    alignb 64
shadow_key_head: resd SHADOW_KEYS
shadow_key_tail: resd SHADOW_KEYS
shadow_key_generation: resd SHADOW_KEYS
shadow_node_face: resd SHADOW_NODES
shadow_node_next: resd SHADOW_NODES
