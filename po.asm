org 0x7C00
bits 16

%define COM1 0x3F8
%define STEP 1
%define WIDTH 4
%define HEIGHT 200
%define BSIZE 5

struc Rect
    .x:     resw 1
    .y:     resw 1
    .updx   resw 1
    .updy   resw 1
    .sizex: resb 1
    .sizey: resb 1
    .xmin:  resw 1
    .ymin:  resw 1
    .xmax:  resw 1
    .ymax:  resw 1
endstruc

start:
    call serial_init
    jmp 0x0000:.go          ; normalisiert CS (falls das BIOS 07C0:0000 nutzt)
.go:


    cli
    ; Alten INT 08h Handler sichern (liegt an 0000:0020h)
    xor  ax, ax
    mov  es, ax
    mov  ax, [es:0x08*4]
    mov  [old_int08], ax
    mov  ax, [es:0x08*4 + 2]
    mov  [old_int08 + 2], ax

    ; Neuen Handler eintragen
    mov  word [es:0x08*4], pit_isr
    mov  [es:0x08*4 + 2], cs

    ; PIT Kanal 0 auf Mode 2 (Rate Generator / Periodisch), Low/High Byte
    mov  al, 00110100b          ; Kanal 0, Access lo/hi, Mode 2, Binary
    out  0x43, al
    mov  ax, 11932              ; 1193182 / 50 Hz = 10 ms
    out  0x40, al               ; Low-Byte
    mov  al, ah
    out  0x40, al               ; High-Byte

    mov ax, 0x0013      ; Grafikmodus 13h
    int 0x10

    mov ax, 0xA000
    mov es, ax

    xor ax, ax
    mov ds, ax
    mov ss, ax
    mov sp, 0x7C00          ; Stack wächst nach unten
    sti
    cld

    xor ax,ax

    mov word [playerA + Rect.x], 0
    mov word [playerA + Rect.y], 0
    mov byte [playerA + Rect.updx], 0
    mov byte [playerA + Rect.updy], 0
    mov byte [playerA + Rect.sizex], WIDTH
    mov byte [playerA + Rect.sizey], HEIGHT
    mov word [playerA + Rect.xmin], 0
    mov word [playerA + Rect.ymin], 0
    mov word [playerA + Rect.xmax], 0
    mov word [playerA + Rect.ymax], 200-HEIGHT

    mov word [playerB + Rect.x], 320-WIDTH
    mov word [playerB + Rect.y], 0
    mov byte [playerB + Rect.updx], 0
    mov byte [playerB + Rect.updy], 0
    mov byte [playerB + Rect.sizex], WIDTH
    mov byte [playerB + Rect.sizey], HEIGHT
    mov word [playerA + Rect.xmin], 320-WIDTH
    mov word [playerA + Rect.ymin], 0
    mov word [playerA + Rect.xmax], 320-WIDTH
    mov word [playerA + Rect.ymax], 200-HEIGHT

    mov ax, .plus
    mov bx, .minus
    mov word [ball + Rect.x], 260
    mov word [ball + Rect.y], 50
    mov word [ball + Rect.updx], ax
    mov word [ball + Rect.updy], bx
    mov byte [ball + Rect.sizex], BSIZE
    mov byte [ball + Rect.sizey], BSIZE
    mov word [ball + Rect.xmin], WIDTH + STEP
    mov word [ball + Rect.ymin], STEP
    mov word [ball + Rect.xmax], 320-WIDTH-BSIZE+1
    mov word [ball + Rect.ymax], 200-BSIZE

    mov cx, 55800

    mov ax, [ticks_20ms]

.play:
    hlt                         ; CPU schläft stromsparend bis zum nächsten Interrupt
    cmp  ax, [ticks_20ms]
    jge   .play                  ; Falls ein anderer IRQ (z.B. Tastatur) geweckt hat, weiter warten
    push cx
    mov  ax, [ticks_20ms]
    push ax

    mov bx, playerA
    mov al, 4
    call .plot

    mov bx, playerB
    mov al, 9
    call .plot

    mov bx, ball
    mov al, 0
    call .plot

    mov bx, ball
    mov ax, [ball + Rect.updx]
    call ax
    mov [ball + Rect.updx], ax

    mov bx, ball
    add bx, 2
    mov ax, [ball + Rect.updy]
    call ax
    mov [ball + Rect.updy], ax

    mov bx, ball
    mov al, 14
    call .plot


    pop ax
    pop cx
    dec cx
    jnz .play

.theend:
    hlt
    jmp .theend

.plot:
    imul di, [bx + Rect.y], 320
    add di, [bx + Rect.x]
    mov dl, byte [bx + Rect.sizey]
    movzx bx, byte [bx + Rect.sizex]
.ploop:
    mov cx, bx
    rep stosb
    add di, 320
    sub di, bx
    dec dl
    jnz .ploop
    ret

; bx: rect
.plus: 
    mov ax, [bx + Rect.x]
    add ax, STEP
    cmp ax, [bx + Rect.xmax]
    jge .switchminus
    ; sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, .plus
    ret
.switchminus:
    mov ax, .minus
    ret

.minus: 
    mov ax, [bx + Rect.x]
    cmp ax, [bx + Rect.xmin]
    jb .switchplus
    sub ax, STEP
    mov [bx + Rect.x], ax
    mov ax, .minus
    ret
.switchplus:
    mov ax, .plus
    ret

; --- 2. Interrupt Service Routine (wird alle 20 ms aufgerufen) ---
pit_isr:
    inc  word [ticks_20ms]      ; Unser eigener 20ms-Zähler (driftfrei!)
    
    ; WICHTIG: EOI (End of Interrupt) an PIC senden, sonst kommt kein weiterer IRQ!
    push ax
    mov  al, 0x20
    out  0x20, al
    pop  ax
    iret

    ; --- Einmalig beim Start aufrufen ---
serial_init:
    mov dx, COM1 + 1
    xor al, al
    out dx, al              ; Alle UART-Interrupts deaktivieren

    mov dx, COM1 + 3
    mov al, 0x80
    out dx, al              ; DLAB (Divisor Latch Access Bit) aktivieren

    mov dx, COM1 + 0
    mov al, 0x03            ; Baudrate: 38400 Baud (Teiler = 3; 0x01 wäre 115200)
    out dx, al
    mov dx, COM1 + 1
    xor al, al
    out dx, al

    mov dx, COM1 + 3
    mov al, 0x03            ; 8 Bits, keine Parität, 1 Stopp-Bit (8N1), DLAB aus
    out dx, al

    mov dx, COM1 + 2
    mov al, 0xC7            ; FIFO aktivieren & leeren
    out dx, al
    ret

; --- Einzelnes Zeichen in AL ausgeben ---
serial_putc:
    push ax
    push dx
    mov ah, al              ; Zeichen in AH retten

    mov dx, COM1            ; Datenregister (0x3F8)
    mov al, ah
    out dx, al              ; Zeichen senden

    pop dx
    pop ax
    ret

poweroff:

mov dx, 0x604
mov ax, 0x2000
out dx, ax          ; QEMU (neuere Versionen, PIIX4/Q35 ACPI)

; plot: BX = Zeiger auf Rect, ES = 0xA000
; zerstört AX, CX, DI
    

times 510-($-$$) db 0
dw 0xAA55

absolute 0x7E00             ; nur Adressen, keine Bytes im Image
playerA : resb Rect_size
playerB : resb Rect_size
ball    : resb Rect_size 
key     : resw 1
ticks_20ms : resw 1
old_int08 :  resw 1
