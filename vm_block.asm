; StopNext (.sn) - Whitespace, Comments, Indentation & Block Helpers
default rel

extern print_err_vm
extern vm_loop

global vm_skip_ws
global vm_exec_py_block
global vm_skip_py_block
global vm_exec_brace_block
global vm_skip_brace_block
global cur_indent
global blk_indent

section .bss
    cur_indent  resd 1          ; Indentation level of current statement
    blk_indent  resd 1          ; Minimum indentation required for active Python block

section .text

; Executes an indented Python block whose parent header had indent = eax
vm_exec_py_block:
    push rax
    call vm_skip_ws
    pop rcx                     ; parent indent in ecx
    mov al, [rsi]
    test al, al
    jz .epb_done
    mov edx, [cur_indent]
    cmp edx, ecx
    jle .epb_done               ; empty or dedented block

    mov eax, [blk_indent]
    push rax
    mov [blk_indent], edx
    call vm_loop
    pop rax
    mov [blk_indent], eax
.epb_done:
    ret

; Skips an indented Python block whose parent header had indent = eax
vm_skip_py_block:
    push rax
    call vm_skip_ws
    pop rcx                     ; parent indent in ecx
.spb_loop:
    mov al, [rsi]
    test al, al
    jz .spb_done
    cmp [cur_indent], ecx
    jle .spb_done
.spb_line:
    mov al, [rsi]
    test al, al
    jz .spb_done
    inc rsi
    cmp al, 10
    jne .spb_line
    push rcx
    call vm_skip_ws
    pop rcx
    jmp .spb_loop
.spb_done:
    ret

vm_exec_brace_block:
    mov eax, [blk_indent]
    push rax
    mov dword [blk_indent], 0
    call vm_loop
    pop rax
    mov [blk_indent], eax
    cmp byte [rsi], '}'
    jne print_err_vm
    inc rsi
    ret

vm_skip_brace_block:
    inc rsi
    mov ecx, 1
.sb_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    inc rsi
    cmp al, '{'
    je .sb_inc
    cmp al, '}'
    je .sb_dec
    jmp .sb_loop
.sb_inc:
    inc ecx
    jmp .sb_loop
.sb_dec:
    dec ecx
    jnz .sb_loop
    ret

; Skips whitespace & comments, updating cur_indent whenever a newline is crossed
vm_skip_ws:
    mov al, [rsi]
    cmp al, ' '
    je .ws_next
    cmp al, 9
    je .ws_next
    cmp al, 13
    je .ws_next
    cmp al, ';'
    je .ws_next
    cmp al, 10
    je .ws_nl
    cmp al, '#'
    je .ws_comment
    ret
.ws_next:
    inc rsi
    jmp vm_skip_ws
.ws_nl:
    inc rsi
    xor ecx, ecx
.ws_indent:
    mov al, [rsi]
    cmp al, ' '
    je .ws_ind_sp
    cmp al, 9
    je .ws_ind_tab
    cmp al, 13
    je .ws_ind_cr
    cmp al, 10
    je .ws_nl                   ; blank line -> reset indent count
    cmp al, '#'
    je .ws_comment
    mov [cur_indent], ecx
    ret
.ws_ind_sp:
    inc ecx
    inc rsi
    jmp .ws_indent
.ws_ind_tab:
    add ecx, 4
    inc rsi
    jmp .ws_indent
.ws_ind_cr:
    inc rsi
    jmp .ws_indent
.ws_comment:
    inc rsi
    mov al, [rsi]
    test al, al
    jz .ws_ret
    cmp al, 10
    je .ws_nl
    jmp .ws_comment
.ws_ret:
    ret
