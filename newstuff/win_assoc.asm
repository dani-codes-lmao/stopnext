; StopNext (.sn) - Windows .sn File Association Registrar (newstuff/win_assoc.asm)
; Registers .sn files in HKCU\Software\Classes and refreshes Windows Explorer
default rel

extern GetModuleFileNameA
extern RegCreateKeyExA
extern RegSetValueExA
extern RegCloseKey
extern SHChangeNotify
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

    cmd_suffix  db '" "%1"', 0

    ok_msg      db "Registered .sn files to open with StopNext!", 13, 10
    ok_len      equ $ - ok_msg

section .text

register_sn_ext:
    push rbx
    push rsi
    push rdi
    sub rsp, 88                 ; 32 shadow + 40 stack args + 16 alignment (3 pushes = odd -> 88+24 = 112 = 16*7)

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

    lea rax, [cmd_str]
    sub rdi, rax
    mov rbx, rdi                ; rbx = byte length including null terminator

    ; 3. RegCreateKeyExA(HKEY_CURRENT_USER, "Software\Classes\.sn", 0, NULL, 0, KEY_WRITE, NULL, &hkey, NULL)
    mov rcx, 0x80000001         ; arg1: HKEY_CURRENT_USER
    lea rdx, [key_ext]          ; arg2: lpSubKey
    xor r8d, r8d                ; arg3: Reserved = 0
    xor r9d, r9d                ; arg4: lpClass = NULL
    mov qword [rsp + 32], 0     ; arg5: dwOptions = REG_OPTION_NON_VOLATILE (0)
    mov qword [rsp + 40], 0x20006 ; arg6: samDesired = KEY_WRITE
    mov qword [rsp + 48], 0     ; arg7: lpSecurityAttributes = NULL
    lea rax, [hkey]
    mov [rsp + 56], rax         ; arg8: phkResult = &hkey
    mov qword [rsp + 64], 0     ; arg9: lpdwDisposition = NULL
    call RegCreateKeyExA

    ; RegSetValueExA(hkey, NULL, 0, REG_SZ, "StopNextFile", prog_len)
    mov rcx, [hkey]             ; arg1: hKey
    xor edx, edx                ; arg2: lpValueName = NULL (Default)
    xor r8d, r8d                ; arg3: Reserved = 0
    mov r9d, 1                  ; arg4: dwType = REG_SZ
    lea rax, [prog_id]
    mov [rsp + 32], rax         ; arg5: lpData
    mov qword [rsp + 40], prog_len ; arg6: cbData
    call RegSetValueExA

    mov rcx, [hkey]
    call RegCloseKey

    ; 4. RegCreateKeyExA(HKEY_CURRENT_USER, "Software\Classes\StopNextFile\shell\open\command", ...)
    mov rcx, 0x80000001
    lea rdx, [key_cmd]
    xor r8d, r8d
    xor r9d, r9d
    mov qword [rsp + 32], 0
    mov qword [rsp + 40], 0x20006
    mov qword [rsp + 48], 0
    lea rax, [hkey]
    mov [rsp + 56], rax
    mov qword [rsp + 64], 0
    call RegCreateKeyExA

    mov rcx, [hkey]
    xor edx, edx
    xor r8d, r8d
    mov r9d, 1                  ; REG_SZ
    lea rax, [cmd_str]
    mov [rsp + 32], rax
    mov qword [rsp + 40], rbx
    call RegSetValueExA

    mov rcx, [hkey]
    call RegCloseKey

    ; 5. Notify Windows Explorer immediately: SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, NULL, NULL)
    mov ecx, 0x08000000         ; SHCNE_ASSOCCHANGED
    xor edx, edx                ; SHCNF_IDLIST (0)
    xor r8d, r8d
    xor r9d, r9d
    call SHChangeNotify

    ; 6. Print confirmation
    mov ecx, -11                ; STD_OUTPUT_HANDLE
    call GetStdHandle
    mov rcx, rax
    lea rdx, [ok_msg]
    mov r8d, ok_len
    lea r9, [reg_bytes]
    mov qword [rsp + 32], 0
    call WriteFile

    add rsp, 88
    pop rdi
    pop rsi
    pop rbx
    ret
