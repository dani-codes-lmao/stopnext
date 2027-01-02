default rel
bits 64

global vm_try_path_stmt
global vm_try_var_method
global vm_try_path_rhs

extern vm_skip_ws
extern vm_read_ident
extern vm_find_var
extern var_types
extern var_strs
extern print_err_vm

extern CreateFileA
extern WriteFile
extern ReadFile
extern CloseHandle
extern DeleteFileA
extern FindFirstFileA
extern FindNextFileA
extern FindClose

section .bss
    fo_path     resb 260
    fo_arg      resb 260
    fo_glob     resb 520
    fo_io_cnt   resd 1
    fo_find_dat resb 320        ; WIN32_FIND_DATAA (cFileName is at offset 44)

section .text

; Helper: parses ("literal" or ident) into rdx buffer (max 255 chars)
; Advances rsi past closing ')'
fo_parse_paren_str:
    call vm_skip_ws
    cmp byte [rsi], '('
    jne print_err_vm
    inc rsi
    call vm_skip_ws

    cmp byte [rsi], '"'
    je .lit
    cmp byte [rsi], "'"
    je .lit

    ; Variable identifier
    push rdx
    call vm_read_ident
    call vm_find_var
    pop rdx
    cmp rax, -1
    je print_err_vm
    lea r8, [var_types]
    cmp byte [r8 + rax], 1
    jne print_err_vm

    shl rax, 8
    lea r8, [var_strs]
    add r8, rax
    xor ecx, ecx
.copy_var:
    mov al, [r8 + rcx]
    mov [rdx + rcx], al
    test al, al
    jz .after_val
    inc ecx
    cmp ecx, 255
    jl .copy_var
    mov byte [rdx + rcx], 0
    jmp .after_val

.lit:
    mov r9b, [rsi]              ; quote char ('"' or "'")
    inc rsi
    xor ecx, ecx
.lit_loop:
    mov al, [rsi]
    test al, al
    jz print_err_vm
    cmp al, r9b
    je .lit_end
    ; Handle \n and \t escapes inside string literals
    cmp al, '\'
    jne .store_ch
    mov ah, [rsi + 1]
    cmp ah, 'n'
    je .esc_n
    cmp ah, 't'
    je .esc_t
    jmp .store_ch
.esc_n:
    mov al, 10
    inc rsi
    jmp .store_ch
.esc_t:
    mov al, 9
    inc rsi
.store_ch:
    cmp ecx, 255
    jge .lit_skip
    mov [rdx + rcx], al
    inc ecx
.lit_skip:
    inc rsi
    jmp .lit_loop
.lit_end:
    mov byte [rdx + rcx], 0
    inc rsi

.after_val:
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

; Helper: expects "()" with optional whitespace inside
fo_expect_empty_parens:
    call vm_skip_ws
    cmp byte [rsi], '('
    jne print_err_vm
    inc rsi
    call vm_skip_ws
    cmp byte [rsi], ')'
    jne print_err_vm
    inc rsi
    ret

; Executes method after '.' when target path is already in [fo_path]
fo_dispatch_method:
    cmp byte [rsi], '.'
    jne print_err_vm
    inc rsi

    ; .write_text(...)
    cmp dword [rsi], 0x74697277     ; "writ"
    jne .chk_touch
    cmp dword [rsi + 4], 0x65745F65 ; "e_te"
    jne .chk_touch
    cmp word [rsi + 8], 0x7478      ; "xt"
    jne .chk_touch
    add rsi, 10
    lea rdx, [fo_arg]
    call fo_parse_paren_str

    sub rsp, 56
    lea rcx, [fo_path]
    mov edx, 0x40000000             ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp + 32], 2         ; CREATE_ALWAYS
    mov qword [rsp + 40], 128       ; FILE_ATTRIBUTE_NORMAL
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .err_pop56
    mov rbx, rax

    ; Compute string length of fo_arg
    lea rdx, [fo_arg]
    xor r8d, r8d
.wt_len:
    cmp byte [rdx + r8], 0
    je .wt_write
    inc r8d
    jmp .wt_len
.wt_write:
    mov rcx, rbx
    lea rdx, [fo_arg]
    lea r9, [fo_io_cnt]
    mov qword [rsp + 32], 0
    call WriteFile

    mov rcx, rbx
    call CloseHandle
    add rsp, 56
    ret

.chk_touch:
    ; .touch()
    cmp dword [rsi], 0x63756F74     ; "touc"
    jne .chk_unlink
    cmp byte [rsi + 4], 'h'
    jne .chk_unlink
    add rsi, 5
    call fo_expect_empty_parens

    sub rsp, 56
    lea rcx, [fo_path]
    mov edx, 0x40000000             ; GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp + 32], 4         ; OPEN_ALWAYS
    mov qword [rsp + 40], 128
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .err_pop56
    mov rcx, rax
    call CloseHandle
    add rsp, 56
    ret

.chk_unlink:
    ; .unlink()
    cmp dword [rsi], 0x696C6E75     ; "unli"
    jne .chk_glob
    cmp word [rsi + 4], 0x6B6E      ; "nk"
    jne .chk_glob
    add rsi, 6
    call fo_expect_empty_parens

    sub rsp, 40
    lea rcx, [fo_path]
    call DeleteFileA
    add rsp, 40
    ret

.chk_glob:
    ; .glob("pattern") -> writes matching filenames to rdi (out_buf), one per line
    cmp dword [rsi], 0x626F6C67     ; "glob"
    jne print_err_vm
    add rsi, 4
    lea rdx, [fo_arg]
    call fo_parse_paren_str

    ; Build "<fo_path>\<fo_arg>" into fo_glob
    lea r8, [fo_path]
    lea r9, [fo_glob]
    xor ecx, ecx
.g_cp1:
    mov al, [r8 + rcx]
    test al, al
    jz .g_sep
    mov [r9 + rcx], al
    inc ecx
    jmp .g_cp1
.g_sep:
    test ecx, ecx
    jz .g_cp2_init
    mov al, [r9 + rcx - 1]
    cmp al, '\'
    je .g_cp2_init
    cmp al, '/'
    je .g_cp2_init
    mov byte [r9 + rcx], '\'
    inc ecx
.g_cp2_init:
    lea r8, [fo_arg]
    xor edx, edx
.g_cp2:
    mov al, [r8 + rdx]
    mov [r9 + rcx], al
    test al, al
    jz .g_find
    inc ecx
    inc edx
    jmp .g_cp2

.g_find:
    sub rsp, 40
    lea rcx, [fo_glob]
    lea rdx, [fo_find_dat]
    call FindFirstFileA
    cmp rax, -1
    je .g_done
    mov rbx, rax

.g_emit:
    lea r8, [fo_find_dat + 44]      ; WIN32_FIND_DATAA.cFileName
    ; Skip "." and ".."
    cmp word [r8], 0x002E
    je .g_next
    cmp word [r8], 0x2E2E
    jne .g_copy_name
    cmp byte [r8 + 2], 0
    je .g_next

.g_copy_name:
    mov al, [r8]
    test al, al
    jz .g_nl
    stosb
    inc r8
    jmp .g_copy_name
.g_nl:
    mov al, 10
    stosb

.g_next:
    mov rcx, rbx
    lea rdx, [fo_find_dat]
    call FindNextFileA
    test eax, eax
    jnz .g_emit

    mov rcx, rbx
    call FindClose
.g_done:
    add rsp, 40
    ret

.err_pop56:
    add rsp, 56
    jmp print_err_vm

; Entry 1: Checks if rsi starts with Path("...").method(...)
; Returns eax = 1 if handled, 0 if not a Path(...) statement
vm_try_path_stmt:
    cmp dword [rsi], 0x68746150     ; "Path"
    jne .not_path
    mov al, [rsi + 4]
    cmp al, '('
    je .is_path
    cmp al, ' '
    jne .not_path
.is_path:
    add rsi, 4
    lea rdx, [fo_path]
    call fo_parse_paren_str
    call fo_dispatch_method
    mov eax, 1
    ret
.not_path:
    xor eax, eax
    ret

; Entry 2: Called in .chk_assign when r12 = var index and [rsi] == '.'
; Executes var.write_text(...) / var.touch() / var.unlink() / var.glob(...)
vm_try_var_method:
    lea r8, [var_types]
    cmp byte [r8 + r12], 1          ; Must be a string variable
    jne print_err_vm

    mov rax, r12
    shl rax, 8
    lea r8, [var_strs]
    add r8, rax
    lea r9, [fo_path]
    xor ecx, ecx
.vm_cp:
    mov al, [r8 + rcx]
    mov [r9 + rcx], al
    test al, al
    jz .vm_go
    inc ecx
    jmp .vm_cp
.vm_go:
    call fo_dispatch_method
    ret

; Entry 3: Handles RHS assignment:
;   p = Path("...")
;   x = Path("...").read_text()
;   x = p.read_text()
; r12 = destination variable index
; Returns eax = 1 if handled, 0 otherwise
vm_try_path_rhs:
    push rsi
    cmp dword [rsi], 0x68746150     ; "Path"
    jne .rhs_check_var
    add rsi, 4
    lea rdx, [fo_path]
    call fo_parse_paren_str

    ; If NOT followed by '.', then this is `p = Path("hello.txt")`
    cmp byte [rsi], '.'
    je .rhs_expect_read

    add rsp, 8                      ; discard saved rsi
    lea rcx, [var_types]
    mov byte [rcx + r12], 1
    mov rax, r12
    shl rax, 8
    lea rdx, [var_strs]
    add rdx, rax
    lea r8, [fo_path]
    xor ecx, ecx
.rhs_store_path:
    mov al, [r8 + rcx]
    mov [rdx + rcx], al
    test al, al
    jz .rhs_path_ok
    inc ecx
    jmp .rhs_store_path
.rhs_path_ok:
    mov eax, 1
    ret

.rhs_check_var:
    call vm_read_ident
    cmp byte [rsi], '.'
    jne .rhs_no
    call vm_find_var
    cmp rax, -1
    je .rhs_no
    lea r8, [var_types]
    cmp byte [r8 + rax], 1
    jne .rhs_no
    shl rax, 8
    lea r8, [var_strs]
    add r8, rax
    lea r9, [fo_path]
    xor ecx, ecx
.rhs_cp:
    mov al, [r8 + rcx]
    mov [r9 + rcx], al
    test al, al
    jz .rhs_expect_read
    inc ecx
    jmp .rhs_cp

.rhs_expect_read:
    cmp byte [rsi], '.'
    jne .rhs_no
    inc rsi
    cmp dword [rsi], 0x64616572     ; "read"
    jne .rhs_no
    cmp dword [rsi + 4], 0x7865745F ; "_tex"
    jne .rhs_no
    cmp byte [rsi + 8], 't'
    jne .rhs_no
    add rsi, 9
    call fo_expect_empty_parens
    add rsp, 8                      ; discard saved rsi

    ; Open and read up to 255 bytes into var_strs[r12]
    sub rsp, 56
    lea rcx, [fo_path]
    mov edx, 0x80000000             ; GENERIC_READ
    mov r8d, 1                      ; FILE_SHARE_READ
    xor r9d, r9d
    mov qword [rsp + 32], 3         ; OPEN_EXISTING
    mov qword [rsp + 40], 128
    mov qword [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    je .rhs_err
    mov rbx, rax

    lea rcx, [var_types]
    mov byte [rcx + r12], 1
    mov rax, r12
    shl rax, 8
    lea rdx, [var_strs]
    add rdx, rax
    mov byte [rdx], 0

    mov rcx, rbx
    mov r8d, 255
    lea r9, [fo_io_cnt]
    mov qword [rsp + 32], 0
    call ReadFile

    mov eax, [fo_io_cnt]
    mov rcx, r12
    shl rcx, 8
    lea rdx, [var_strs]
    add rdx, rcx
    mov byte [rdx + rax], 0

    mov rcx, rbx
    call CloseHandle
    add rsp, 56
    mov eax, 1
    ret

.rhs_no:
    pop rsi
    xor eax, eax
    ret

.rhs_err:
    add rsp, 56
    jmp print_err_vm
