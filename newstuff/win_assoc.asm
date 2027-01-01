; StopNext (.sn) - Windows .sn File Association Registrar (newstuff/win_assoc.asm)
; Registers .sn files in HKCU\Software\Classes (no Admin required!)
default rel

extern GetModuleFileNameA
extern RegCreateKeyExA
extern RegSetValueExA
extern RegCloseKey
extern GetStdHandle
extern WriteFile

global register_sn_ext

section .bss
    exe_path    resb 260
    cmd_str     resb 300
    hkey        resq 1
    reg_bytes   resd 1

section .data
    key_ext     db "Software\Classes\.sn", 0
    key_cmd     db "Software\Classes\StopNextFile\shell\open\command", 0
    prog_id     db "StopNextFile", 0
    prog_len    equ $ - prog_id

    cmd_prefix  db '"', 0
    cmd_suffix  db '" "%1"', 0

    ok_msg      db "Registered .sn files to open with StopNext!", 13, 10
    ok_len      equ $ - ok_msg

section .text

; Registers .sn -> StopNextFile -> "<path_to_stopnext.exe>" "%1"
register_sn_ext:
    push rbx
    push rsi
    push rdi
    sub rsp, 72                 ; Shadow space + stack args + alignment

    ; 1. Get full path of currently running stopnext.exe
    xor ecx, ecx                ; NULL = current executable
    lea rdx, [exe_path]
    mov r8d, 260
    call GetModuleFileNameA

    ; 2. Build command string: "<exe_path>" "%1"
    lea rdi, [cmd_str]
    mov byte [rdi], '"'
    inc rdi
    lea rsi, [exe_path]
.copy_exe:
    lodsb
    test al, al
    jz .add_suffix
    stosb
    jmp .copy_exe
.add_suffix:
    lea rsi, [cmd_suffix]
.copy_suf:
    lodsb
    stosb
    test al, al
    jnz .copy_suf

    ; Calculate cmd_str length (including null terminator)
    lea rax, [cmd_str]
    sub rdi, rax
    mov rbx, rdi                ; rbx = byte length of cmd_str

    ; 3. Create HKCU\Software\Classes\.sn and set default value to "StopNextFile"
    mov rcx, 0x80000001         ; HKEY_CURRENT_USER
    lea rdx, [key_ext]
    xor r8d, r8d
    xor r9, r9
    mov qword [rsp + 32], 0     ; REG_OPTION_NON_VOLATILE
    mov qword [rsp + 40], 0x20006 ; KEY_WRITE
    mov qword [rsp + 48], 0
    lea rax, [hkey]
    mov [rsp + 56], rax
    mov qword [rsp + 64], 0
    call RegCreateKeyExA

    mov rcx, [hkey]
    xor edx, edx                ; NULL = (Default) value
    xor r8d, r8d
    mov r9d, 1                  ; REG_SZ
    lea rax, [prog_id]
    mov [rsp + 32], rax
    mov qword [rsp + 40], prog_len
    call RegSetValueExA

    mov rcx, [hkey]
    call RegCloseKey

    ; 4. Create HKCU\Software\Classes\StopNextFile\shell\open\command
    mov rcx, 0x80000001         ; HKEY_CURRENT_USER
    lea rdx, [key_cmd]
    xor r8d, r8d
    xor r9, r9
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0x20006
    mov qword [rsp + 48], 0
    lea rax, [hkey]
    mov [rsp + 56], rax
    mov qword [rsp + 64], 0
    call RegCreateKeyExA

    mov rcx, [hkey]
    xor edx, edx                ; (Default) value
    xor r8d, r8d
    mov r9d, 1                  ; REG_SZ
    lea rax, [cmd_str]
    mov [rsp + 32], rax
    mov [rsp + 40], rbx
    call RegSetValueExA

    mov rcx, [hkey]
    call RegCloseKey

    ; 5. Print confirmation message
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [ok_msg]
    mov r8d, ok_len
    lea r9, [reg_bytes]
    mov qword [rsp + 32], 0
    call WriteFile

    add rsp, 72
    pop rdi
    pop rsi
    pop rbx
    ret
