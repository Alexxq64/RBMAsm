option casemap:none

includelib kernel32.lib
includelib user32.lib
includelib advapi32.lib
includelib shell32.lib

extern GetModuleHandleA: proc
extern ExitProcess: proc
extern RegisterClassExA: proc
extern CreateWindowExA: proc
extern DefWindowProcA: proc
extern GetMessageA: proc
extern TranslateMessage: proc
extern DispatchMessageA: proc
extern ShowWindow: proc
extern PostQuitMessage: proc
extern MessageBoxA: proc
extern RegCreateKeyExA: proc
extern RegSetValueExA: proc
extern RegCloseKey: proc
extern SendMessageTimeoutA: proc
extern SetWindowTextA: proc
extern SHEmptyRecycleBinA: proc

; Константы
WM_DESTROY      equ 2
WM_COMMAND      equ 111h
CS_HREDRAW      equ 2
CS_VREDRAW      equ 1
WS_OVERLAPPEDWINDOW equ 0CF0000h
WS_VISIBLE      equ 10000000h
WS_CHILD        equ 40000000h
WS_BORDER       equ 800000h
SW_SHOW         equ 5
COLOR_WINDOW    equ 5
ID_BUTTON_TOGGLE equ 1001
ID_BUTTON_CLEAR  equ 1002
BN_CLICKED      equ 0
HKEY_LOCAL_MACHINE equ 80000002h
KEY_SET_VALUE   equ 20002h
REG_DWORD       equ 4
SHERB_NOCONFIRMATION equ 1h
SHERB_NOPROGRESSUI equ 2h
SHERB_NOSOUND   equ 4h
REG_OPTION_NON_VOLATILE equ 0

.data
ClassName       db "RecycleBinControl",0
AppName         db "Recycle Bin Control",0
ButtonToggleText db "Toggle Recycle Bin",0
ButtonClearText db "Clear Recycle Bin",0
BUTTON_CLASS    db "BUTTON",0

; Реестр и политики
szPolicyPath    db "Software\Microsoft\Windows\CurrentVersion\Policies\Explorer",0
szValueName     db "NoRecycleFiles",0
szPolicy        db "Policy",0

; Сообщения
MsgEnabled      db "Recycle Bin ON",0
MsgDisabled     db "Recycle Bin OFF",0
MsgError        db "Error: Operation failed!",0
MsgAdminError   db "Administrator rights required!",0
MsgEmpty        db "Recycle Bin is already empty",0

.data?
hInstance       dq ?
hWndMain        dq ?
hButtonToggle   dq ?
hButtonClear    dq ?
wc              db 80 dup(?)
msg             db 48 dup(?)
hKey            dq ?
disposition     dd ?
currentState    dd 0  ; 0 = включена, 1 = выключена

.code

; Главная процедура
main proc
    sub rsp, 28h
    
    ; Получаем handle модуля
    xor rcx, rcx
    call GetModuleHandleA
    mov hInstance, rax
    
    ; Заполняем структуру WNDCLASSEXA
    mov dword ptr [wc], 80        ; cbSize
    mov dword ptr [wc+4], CS_HREDRAW or CS_VREDRAW
    lea rax, WndProc
    mov qword ptr [wc+8], rax     ; lpfnWndProc
    mov dword ptr [wc+16], 0      ; cbClsExtra
    mov dword ptr [wc+20], 0      ; cbWndExtra
    mov rax, hInstance
    mov qword ptr [wc+24], rax    ; hInstance
    mov qword ptr [wc+32], 0      ; hIcon
    mov qword ptr [wc+40], 0      ; hCursor
    mov qword ptr [wc+48], COLOR_WINDOW + 1 ; hbrBackground
    mov qword ptr [wc+56], 0      ; lpszMenuName
    lea rax, ClassName
    mov qword ptr [wc+64], rax    ; lpszClassName
    mov qword ptr [wc+72], 0      ; hIconSm
    
    ; Регистрируем класс окна
    lea rcx, wc
    call RegisterClassExA
    test rax, rax
    jz Exit
    
    ; Создаем главное окно
    xor rcx, rcx                ; dwExStyle
    lea rdx, ClassName          ; lpClassName
    lea r8, AppName             ; lpWindowName
    mov r9d, WS_OVERLAPPEDWINDOW ; dwStyle
    
    mov qword ptr [rsp+20h], 100    ; X
    mov qword ptr [rsp+28h], 100    ; Y
    mov qword ptr [rsp+30h], 270   ; nWidth
    mov qword ptr [rsp+38h], 130    ; nHeight
    mov qword ptr [rsp+40h], 0      ; hWndParent
    mov qword ptr [rsp+48h], 0      ; hMenu
    mov rax, hInstance
    mov qword ptr [rsp+50h], rax    ; hInstance
    mov qword ptr [rsp+58h], 0      ; lpParam
    
    call CreateWindowExA
    mov hWndMain, rax
    test rax, rax
    jz Exit
    
    ; Создаем кнопку "Toggle Recycle Bin"
    xor rcx, rcx                ; dwExStyle
    lea rdx, BUTTON_CLASS       ; lpClassName
    lea r8, ButtonToggleText    ; lpWindowName
    mov r9d, WS_CHILD or WS_VISIBLE or WS_BORDER ; dwStyle
    
    mov qword ptr [rsp+20h], 20     ; X
    mov qword ptr [rsp+28h], 10     ; Y
    mov qword ptr [rsp+30h], 220    ; nWidth
    mov qword ptr [rsp+38h], 30     ; nHeight
    mov rax, hWndMain
    mov qword ptr [rsp+40h], rax    ; hWndParent
    mov qword ptr [rsp+48h], ID_BUTTON_TOGGLE ; hMenu (ID)
    mov rax, hInstance
    mov qword ptr [rsp+50h], rax    ; hInstance
    mov qword ptr [rsp+58h], 0      ; lpParam
    
    call CreateWindowExA
    mov hButtonToggle, rax
    
    ; Создаем кнопку "Clear Recycle Bin"
    xor rcx, rcx                ; dwExStyle
    lea rdx, BUTTON_CLASS       ; lpClassName
    lea r8, ButtonClearText     ; lpWindowName
    mov r9d, WS_CHILD or WS_VISIBLE or WS_BORDER ; dwStyle
    
    mov qword ptr [rsp+20h], 20     ; X
    mov qword ptr [rsp+28h], 50     ; Y
    mov qword ptr [rsp+30h], 220    ; nWidth
    mov qword ptr [rsp+38h], 30     ; nHeight
    mov rax, hWndMain
    mov qword ptr [rsp+40h], rax    ; hWndParent
    mov qword ptr [rsp+48h], ID_BUTTON_CLEAR ; hMenu (ID)
    mov rax, hInstance
    mov qword ptr [rsp+50h], rax    ; hInstance
    mov qword ptr [rsp+58h], 0      ; lpParam
    
    call CreateWindowExA
    mov hButtonClear, rax

    ; При запуске гарантируем, что корзина включена и показываем статус
    mov ecx, 0
    call SetRecycleBinState

    ; Показываем окно
    mov rcx, hWndMain
    mov edx, SW_SHOW
    call ShowWindow
    
    ; Цикл сообщений
MessageLoop:
    lea rcx, msg
    xor rdx, rdx
    xor r8, r8
    xor r9, r9
    call GetMessageA
    test eax, eax
    jz Exit
    
    lea rcx, msg
    call TranslateMessage
    
    lea rcx, msg
    call DispatchMessageA
    jmp MessageLoop
    
Exit:
    xor rcx, rcx
    call ExitProcess
main endp

; Обработчик оконных сообщений
WndProc proc
    push rbp
    mov rbp, rsp
    sub rsp, 20h
    
    cmp edx, WM_DESTROY
    je OnDestroy
    
    cmp edx, WM_COMMAND
    je OnCommand
    
    jmp DefWindowProc
    
OnDestroy:
    xor rcx, rcx
    call PostQuitMessage
    xor rax, rax
    jmp ExitWndProc
    
OnCommand:
    mov rax, r8
    shr rax, 16
    cmp ax, BN_CLICKED
    jne DefWindowProc
    
    mov rax, r8
    and eax, 0FFFFh
    
    cmp eax, ID_BUTTON_TOGGLE
    je ButtonToggleClicked
    
    cmp eax, ID_BUTTON_CLEAR
    je ButtonClearClicked
    
    jmp DefWindowProc
    
ButtonToggleClicked:
    call ToggleRecycleBin
    jmp ExitWndProc
    
ButtonClearClicked:
    call ClearRecycleBin
    jmp ExitWndProc
    
DefWindowProc:
    mov rsp, rbp
    pop rbp
    jmp DefWindowProcA
    
ExitWndProc:
    mov rsp, rbp
    pop rbp
    ret
WndProc endp

; Функция установки состояния корзины
SetRecycleBinState proc
    push rbp
    mov rbp, rsp
    sub rsp, 60h
    
    ; Сохраняем состояние
    mov currentState, ecx
    
    ; Создаем/открываем ключ реестра
    mov ecx, HKEY_LOCAL_MACHINE
    lea rdx, szPolicyPath
    xor r8, r8
    xor r9, r9
    mov dword ptr [rsp+20h], REG_OPTION_NON_VOLATILE
    mov dword ptr [rsp+28h], KEY_SET_VALUE
    xor rax, rax
    mov [rsp+30h], rax
    lea rax, hKey
    mov [rsp+38h], rax
    lea rax, disposition
    mov [rsp+40h], rax
    call RegCreateKeyExA
    
    test eax, eax
    jnz error
    
    ; Устанавливаем значение в реестре
    mov rcx, hKey
    lea rdx, szValueName
    xor r8, r8
    mov r9d, REG_DWORD
    lea rax, currentState
    mov [rsp+20h], rax
    mov dword ptr [rsp+28h], 4
    call RegSetValueExA
    
    test eax, eax
    jnz error
    
    ; Закрываем ключ реестра
    mov rcx, hKey
    call RegCloseKey
    
    ; Уведомляем систему об изменении
    mov rcx, 0FFFFh  ; HWND_BROADCAST
    mov edx, 1Ah     ; WM_SETTINGCHANGE
    xor r8, r8
    lea r9, szPolicy
    mov dword ptr [rsp+20h], 1  ; SMTO_BLOCK
    mov dword ptr [rsp+28h], 5000 ; Timeout
    xor rax, rax
    mov [rsp+30h], rax
    call SendMessageTimeoutA
    
    ; Обновляем заголовок окна и текст кнопки
    cmp currentState, 0
    je enable_bin
    
    ; Корзина отключена
    mov rcx, hWndMain
    lea rdx, MsgDisabled
    call SetWindowTextA
    jmp exit
    
enable_bin:
    ; Корзина включена
    mov rcx, hWndMain
    lea rdx, MsgEnabled
    call SetWindowTextA
    
exit:
    mov rsp, rbp
    pop rbp
    ret
    
error:
    ; Сообщение об ошибке
    xor rcx, rcx
    lea rdx, MsgError
    lea r8, AppName
    xor r9, r9
    call MessageBoxA
    mov rsp, rbp
    pop rbp
    ret
SetRecycleBinState endp

; Функция переключения состояния корзины
ToggleRecycleBin proc
    push rbp
    mov rbp, rsp
    
    ; Инвертируем текущее состояние
    mov eax, currentState
    xor eax, 1
    mov ecx, eax
    call SetRecycleBinState
    
    mov rsp, rbp
    pop rbp
    ret
ToggleRecycleBin endp

; Функция очистки корзины
ClearRecycleBin proc
    push rbp
    mov rbp, rsp
    sub rsp, 20h
    
    ; Вызываем SHEmptyRecycleBinA с правильными параметрами
    xor rcx, rcx        ; hWnd = NULL
    xor rdx, rdx        ; pszRootPath = NULL (все диски)
    mov r8d, SHERB_NOCONFIRMATION or SHERB_NOPROGRESSUI or SHERB_NOSOUND
    call SHEmptyRecycleBinA
    
    ; Проверяем результат
    test eax, eax
    jnz error_empty
    
    ; Если очистка прошла успешно, просто выходим без сообщения
    jmp exit
    
error_empty:
    ; Сообщение о пустой корзине
    xor rcx, rcx
    lea rdx, MsgEmpty
    lea r8, AppName
    xor r9, r9
    call MessageBoxA
    
exit:
    mov rsp, rbp
    pop rbp
    ret
ClearRecycleBin endp

end