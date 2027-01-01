; StopNext (.sn) - Variable Symbol Table & Identifier Parser
default rel

extern print_err_vm

global vm_is_alpha
global vm_read_ident
global vm_find_var
global vm_find_or_create_var
global var_types
global var_nums
global var_strs
global ident_buf

section .bss
    var_names   resb 64 * 32    ; Up to 64 variables (32-byte null-terminated names)
    var_types   resb 64         ; 0 = number (double), 1 = string
    var_nums    resq 64         ; 64-bit IEEE-754 float values
    var_strs    resb 64 * 256   ; 256-byte string storage per variable
    var_count   resd 1
    ident_buf   resb 32

section .text

vm_is_alpha:
    cmp al, '_'
    je .yes_a
    cmp al, 'a'
    jl .chk_cap
    cmp al, 'z'
    jle .yes_a
.chk_cap:
    cmp al, 'A'
    jl .no_a
    cmp al, 'Z'
    jle .yes_a
.no_a:
    xor eax, eax
    ret
.yes_a:
    mov eax, 1
    ret

vm_read_ident:
    lea rdx, [ident_buf]
    xor ecx, ecx
.ri_loop:
    mov al, [rsi]
    cmp al, '_'
    je .ri_take
    cmp al, 'a'
    jl .ri_cap
    cmp al, 'z'
    jle .ri_take
.ri_cap:
    cmp al, 'A'
    jl .ri_num
    cmp al, 'Z'
    jle .ri_take
.ri_num:
    cmp al, '0'
    jl .ri_done
    cmp al, '9'
    jg .ri_done
.ri_take:
    cmp ecx, 30
    jge .ri_skip
    mov [rdx + rcx], al
    inc ecx
.ri_skip:
    inc rsi
    jmp .ri_loop
.ri_done:
    mov byte [rdx + rcx], 0
    ret

; Finds ident_buf in var_names -> returns index in rax, or -1 if not found
vm_find_var:
    xor eax, eax
    mov ecx, [var_count]
.fv_loop:
    cmp eax, ecx
    jge .fv_not_found
    mov rdx, rax
    shl rdx, 5                  ; * 32
    lea r8, [var_names]
    add r8, rdx
    lea r9, [ident_buf]
.fv_cmp:
    mov dl, [r8]
    mov r10b, [r9]
    cmp dl, r10b
    jne .fv_next
    test dl, dl
    jz .fv_found
    inc r8
    inc r9
    jmp .fv_cmp
.fv_next:
    inc eax
    jmp .fv_loop
.fv_found:
    ret
.fv_not_found:
    mov rax, -1
    ret

; Finds or creates variable in ident_buf -> returns index in r12
vm_find_or_create_var:
    call vm_find_var
    cmp rax, -1
    jne .foc_ok
    mov eax, [var_count]
    cmp eax, 64
    jge print_err_vm
    inc dword [var_count]
    mov rdx, rax
    shl rdx, 5
    lea r8, [var_names]
    add r8, rdx
    lea r9, [ident_buf]
.foc_copy:
    mov dl, [r9]
    mov [r8], dl
    test dl, dl
    jz .foc_ok
    inc r8
    inc r9
    jmp .foc_copy
.foc_ok:
    mov r12, rax
    ret
