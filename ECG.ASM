.model small
.stack 200h

MAXN    equ 2000        ; max samples
VIEW    equ 450         ; samples per screen
PX      equ 178         ; plot left
PBOT    equ 310         ; plot bottom
PH      equ 250         ; plot height

TXT macro row, col, color, string
    mov dx, row*256+col
    mov bl, color
    mov si, offset string
    call PrintAt
endm
BOX macro x1, y1, x2, y2
    HL x1, x2, y1
    HL x1, x2, y2
    VL x1, y1, y2
    VL x2, y1, y2
endm
HL macro x1, x2, y
    mov cx, x1
    mov dx, y
    mov bx, x2
    call HLine
endm
VL macro x, y1, y2
    mov cx, x
    mov dx, y1
    mov bx, y2
    call VLine
endm

.data
sTitle  db 'ECG ANALYZER',0
sMenu   db 'MAIN MENU',0
sRec    db '[1] RECORD 1    ',0
        db '[2] Record 2    ',0
        db '[3] Record 3    ',0
        db '[4] Record 4    ',0
        db '[5] Record 5    ',0
        db '[6] Record 6    ',0
sType   db '[M] Manual Input',0
sPause  db '[SPACE] Pause',0
sOpt    db 'ANALYSIS',0
sA      db '[A] Analyze',0
sArr    db '[<][>] Scroll',0
sEsc    db '[ESC] Exit',0
sSig    db 'ECG SIGNAL',0
sRes    db 'RESULTS',0
sNone   db 'Choose a record from the menu',0
sErr    db 'File not found / bad data',0
sPress  db 'Press A to analyze',0
sSamp   db 'Samples      :',0
sFs     db 'Rate (Hz)    :',0
sFrom   db 'View from    :',0
sBeats  db 'R peaks      :',0
sBpm    db 'BPM          :',0
sAvg    db 'Avg R-R (ms) :',0
sMin    db 'Min R-R (ms) :',0
sMax    db 'Max R-R (ms) :',0
sReg    db 'Rhythm: REGULAR',0
sIrr    db 'Rhythm: IRREGULAR !',0
sFast   db 'Rate: above 100',0
sSlow   db 'Rate: below 60',0
sNorm   db 'Rate: 60-100',0
sFew    db 'Not enough beats to analyze',0
sNote   db 'Educational only, not a diagnosis',0
sAskFs  db 'Sampling rate in Hz (50-1000): ',0
sAskS   db 'Type samples (-1000..1000) separated by spaces.',0
sAskE   db 'Press Enter on an empty line to finish.',0
sBlank  db '     ',0
sNull   db 0
fname   db 'REC1.TXT',0
acc     dw 0
cur     dw 0                ; sample being drawn

inbuf   db 120, 0, 121 dup(0)
fbuf    db 14000 dup(0)
ecg     dw MAXN dup(0)
hp      dw MAXN dup(0)      ; signal minus baseline
peaks   dw 200 dup(0)
n       dw 0
srate      dw 0
needFs  db 0
done    db 0                ; analyzed?
bad     db 0                ; load error?
vstart  dw 0
npk     dw 0
vmin    dw 0
range   dw 0
thr     dw 0
refr    dw 0
bpm     dw 0
avgms   dw 0
minrr   dw 0
maxrr   dw 0
avgrr   dw 0
color   db 0
prevy   dw 0

.code
main proc
   .startup
Redraw:
    call DrawScreen
KeyLoop:
    mov ah, 0
    int 16h
    cmp al, 27
    je  Quit
    cmp al, '1'
    jb  K3
    cmp al, '6'
    ja  K3
    mov fname+3, al         ; REC1.TXT .. REC6.TXT
    mov dx, offset fname
    call LoadFile
    jmp Redraw
K3: mov bl, al
    or  bl, 20h
    cmp bl, 'm'
    jne K4
    call Manual
    jmp Redraw
K4: or  al, 20h
    cmp al, 'a'
    jne K5
    cmp n, 3
    jb  KeyLoop
    call Analyze
    mov vstart, 0           ; replay from the start with R marks
    jmp Redraw
K5: cmp ah, 4Dh             ; right arrow
    jne K6
    mov ax, vstart
    add ax, VIEW
    cmp ax, n
    jae KeyLoop
    mov vstart, ax
    jmp Redraw
K6: cmp ah, 4Bh             ; left arrow
    jne KeyLoop
    cmp vstart, VIEW
    jb  KeyLoop
    sub vstart, VIEW
    jmp Redraw
Quit:
    mov ax, 3
    int 10h
    .exit
main endp

; ---------- drawing ----------
PrintAt proc                ; DH=row DL=col BL=color SI=string
    mov ah, 2
    mov bh, 0
    int 10h
PA1:
    mov al, [si]
    inc si
    cmp al, 0
    je  PA2
    mov ah, 0Eh
    mov bh, 0
    int 10h
    jmp PA1
PA2:
    ret
PrintAt endp

PrintNum proc               ; AX=number, at cursor, BL=color
    xor cx, cx
    mov di, 10
PN1:
    xor dx, dx
    div di
    push dx
    inc cx
    cmp ax, 0
    jne PN1
PN2:
    pop ax
    add al, '0'
    mov ah, 0Eh
    mov bh, 0
    int 10h
    loop PN2
    ret
PrintNum endp

Pixel proc                  ; CX=x DX=y
    push bx                 ; BX holds the line end, keep it
    mov ah, 0Ch
    mov al, color
    mov bh, 0
    int 10h
    pop bx
    ret
Pixel endp

HLine proc                  ; from CX to BX at row DX
HL1:
    call Pixel
    inc cx
    cmp cx, bx
    jle HL1
    ret
HLine endp

VLine proc                  ; column CX from DX to BX
VL1:
    call Pixel
    inc dx
    cmp dx, bx
    jle VL1
    ret
VLine endp

DrawScreen proc
    mov ax, 12h             ; set mode = clear screen
    int 10h
    TXT 0, 34, 11, sTitle
    mov color, 9
    BOX 4, 24, 160, 476
    BOX 170, 24, 635, 318
    BOX 170, 326, 635, 476
    TXT 2, 2, 14, sMenu
    mov cx, 6
    mov dh, 4
    mov si, offset sRec
DSm:
    push cx
    push dx
    mov dl, 2
    mov bl, 15
    call PrintAt            ; leaves SI at the next name
    pop dx
    pop cx
    inc dh
    loop DSm
    TXT 10, 2, 15, sType
    TXT 12, 2, 14, sOpt
    TXT 14, 2, 15, sA
    TXT 16, 2, 15, sArr
    TXT 18, 2, 15, sPause
    TXT 26, 2, 12, sEsc
    TXT 2, 23, 14, sSig
    TXT 21, 23, 14, sRes
    cmp bad, 0
    je  DS0
    TXT 10, 36, 12, sErr
    ret
DS0:
    cmp n, 3
    jae DS1
    TXT 10, 34, 7, sNone
    ret
DS1:
    call DrawGrid
    TXT 23, 23, 7, sSamp
    mov ax, n
    call PrintNum
    TXT 24, 23, 7, sFs
    mov ax, srate
    call PrintNum
    TXT 25, 23, 7, sFrom
    mov ax, vstart
    call PrintNum
    cmp done, 0
    jne DS2
    TXT 27, 23, 10, sPress
    jmp DrawSignal
DS2:
    TXT 28, 23, 8, sNote
    TXT 23, 47, 15, sBeats
    mov ax, npk
    call PrintNum
    cmp npk, 2
    jae DS3
    TXT 27, 23, 12, sFew
    jmp DrawSignal
DS3:
    TXT 24, 47, 15, sBpm
    mov ax, bpm
    call PrintNum
    TXT 25, 47, 15, sAvg
    mov ax, avgms
    call PrintNum
    TXT 26, 47, 15, sMin
    mov ax, minrr
    call ToMs
    call PrintNum
    TXT 27, 47, 15, sMax
    mov ax, maxrr
    call ToMs
    call PrintNum
    ; irregular if (max-min) is more than 15% of the average
    mov ax, maxrr
    sub ax, minrr
    mov cx, 100
    mul cx
    mov di, dx
    mov si, ax
    mov ax, avgrr
    mov cx, 15
    mul cx
    cmp di, dx
    ja  DSirr
    jb  DSreg
    cmp si, ax
    ja  DSirr
DSreg:
    TXT 26, 23, 10, sReg
    jmp DSrate
DSirr:
    TXT 26, 23, 12, sIrr
DSrate:
    cmp bpm, 100
    jbe DS4
    TXT 27, 23, 12, sFast
    jmp DrawSignal
DS4:
    cmp bpm, 60
    jae DS5
    TXT 27, 23, 12, sSlow
    jmp DrawSignal
DS5:
    TXT 27, 23, 10, sNorm
    jmp DrawSignal
DrawScreen endp

ToMs proc                   ; AX samples -> AX milliseconds
    mov cx, 1000
    mul cx
    div srate
    ret
ToMs endp

GetY proc                   ; SI=sample index -> AX=screen y
    mov bx, si
    shl bx, 1
    mov ax, ecg[bx]
    sub ax, vmin
    mov cx, PH
    mul cx
    div range
    mov cx, PBOT
    sub cx, ax
    mov ax, cx
    ret
GetY endp

DrawSignal proc             ; moving trace, screen after screen
    mov acc, 0
SG0:
    mov si, vstart
    call GetY
    mov prevy, ax
    mov di, PX              ; DI = screen x
SG1:
    call GetY
    mov dx, ax
    mov bx, prevy
    mov prevy, ax
    cmp dx, bx
    jle SG2
    xchg dx, bx
SG2:
    inc bx                  ; 2 pixels thick
    mov cx, di
    mov color, 10
    call VLine
    cmp done, 0
    je  SG3
    call MarkPeak
SG3:
    ; real time: screen refreshes 60 times a second
    add acc, 60
SG4:
    mov ax, acc
    cmp ax, srate
    jb  SG5
    sub ax, srate
    mov acc, ax
    call WaitFrame
    jmp SG4
SG5:
    mov ah, 1               ; key pressed?
    int 16h
    jz  SG6
    cmp al, ' '
    jne SG9                 ; stop, main loop handles the key
    mov ah, 0
    int 16h                 ; remove the space
    mov ah, 0
    int 16h                 ; paused: wait for a key
    cmp al, ' '
    je  SG6
    mov cx, ax              ; other key: put it back and stop
    mov ah, 5
    int 16h
    jmp SG9
SG6:
    inc di
    inc si
    cmp si, n
    jae SG9
    mov ax, si
    sub ax, vstart
    cmp ax, VIEW
    jb  SG1
    mov vstart, si          ; next screen
    call ClearPlot
    jmp SG0
SG9:
    ret
DrawSignal endp

MarkPeak proc               ; red square if sample SI is an R peak
    mov bx, 0
    mov cx, npk
    jcxz MP9
MP1:
    cmp peaks[bx], si
    je  MP2
    add bx, 2
    loop MP1
    ret
MP2:
    call GetY
    sub ax, 8
    mov dx, ax
    mov color, 12
    mov bp, 5
MP3:
    mov cx, di
    sub cx, 2
    mov bx, di
    add bx, 2
    call HLine
    inc dx
    dec bp
    jnz MP3
MP9:
    ret
MarkPeak endp

WaitFrame proc              ; wait for the next vertical retrace
    mov dx, 3DAh
WF1:
    in  al, dx
    test al, 8
    jnz WF1
WF2:
    in  al, dx
    test al, 8
    jz  WF2
    ret
WaitFrame endp

DrawGrid proc               ; dotted monitor grid
    mov color, 8
    mov dx, 60
GR1:
    mov cx, PX
GR2:
    call Pixel
    add cx, 5
    cmp cx, PX+VIEW
    jb  GR2
    add dx, 25
    cmp dx, PBOT
    jbe GR1
    ret
DrawGrid endp

ClearPlot proc
    mov ax, 0600h           ; clear text rows 3-19 inside the box
    mov bh, 0
    mov cx, 0316h
    mov dx, 134Eh
    int 10h
    mov color, 9
    HL 170, 635, 318
    call DrawGrid
    TXT 25, 37, 7, sBlank    ; erase old "View from" number
    mov dx, 25*256+37
    mov bl, 7
    mov si, offset sNull
    call PrintAt
    mov ax, vstart
    call PrintNum
    ret
ClearPlot endp

; ---------- input ----------
; Parse CX characters at SI. Numbers go into ecg[] (or srate first)
Parse proc
PS0:
    xor ax, ax              ; AX = value
    xor bp, bp              ; BP = digits found
    xor di, di              ; DI = negative flag
PS1:
    jcxz PS4
    mov bl, [si]
    inc si
    dec cx
    cmp bl, '-'
    jne PS2
    mov di, 1
    jmp PS1
PS2:
    cmp bl, '0'
    jb  PS4
    cmp bl, '9'
    ja  PS4
    inc bp
    cmp ax, 1000
    ja  PS1                 ; stop growing (clamped below)
    mov dx, 10
    mul dx
    sub bl, '0'
    mov bh, 0
    add ax, bx
    jmp PS1
PS4:
    cmp bp, 0
    je  PS8
    cmp ax, 1000
    jbe PS5
    mov ax, 1000
PS5:
    cmp di, 0
    je  PS6
    neg ax
PS6:
    cmp needFs, 0
    je  PS7
    mov srate, ax
    mov needFs, 0
    jmp PS8
PS7:
    cmp n, MAXN
    jae PS8
    mov bx, n
    shl bx, 1
    mov ecg[bx], ax
    inc n
PS8:
    cmp cx, 0
    jne PS0
    ret
Parse endp

Reset proc
    mov n, 0
    mov srate, 0
    mov done, 0
    mov bad, 0
    mov vstart, 0
    mov needFs, 1
    ret
Reset endp

; File format: first number = sampling rate, then the samples
LoadFile proc               ; DX = file name
    call Reset
    mov ax, 3D00h
    int 21h
    jc  LF9
    mov bx, ax
    mov ah, 3Fh
    mov cx, 14000
    mov dx, offset fbuf
    int 21h
    jc  LF9
    push ax
    mov ah, 3Eh
    int 21h
    pop cx
    mov si, offset fbuf
    jcxz LF9
    call Parse
    call Prepare
    ret
LF9:
    mov bad, 1
    ret
LoadFile endp

ReadLine proc               ; returns SI=text CX=length
    mov ah, 0Ah
    mov dx, offset inbuf
    int 21h
    mov ah, 2
    mov dl, 13
    int 21h
    mov dl, 10
    int 21h
    mov cl, inbuf+1
    mov ch, 0
    mov si, offset inbuf+2
    ret
ReadLine endp

Manual proc
    call Reset
    mov ax, 12h
    int 10h
    TXT 1, 0, 14, sAskS
    TXT 2, 0, 14, sAskE
    TXT 4, 0, 15, sAskFs
    call ReadLine
    jcxz MN9
    call Parse
MN1:
    call ReadLine
    jcxz MN2
    call Parse
    jmp MN1
MN2:
    call Prepare
    ret
MN9:
    mov bad, 1
    ret
Manual endp

; check data and find min / range for scaling
Prepare proc
    cmp n, 3
    jb  PR9
    cmp srate, 50
    jl  PR9
    cmp srate, 1000
    jg  PR9
    mov cx, n
    mov si, offset ecg
    mov ax, [si]            ; AX = min
    mov dx, ax              ; DX = max
PR1:
    mov bx, [si]
    add si, 2
    cmp bx, ax
    jge PR2
    mov ax, bx
PR2:
    cmp bx, dx
    jle PR3
    mov dx, bx
PR3:
    loop PR1
    mov vmin, ax
    sub dx, ax
    jnz PR4
    mov dx, 1
PR4:
    mov range, dx
    ret
PR9:
    mov bad, 1
    mov n, 0
    ret
Prepare endp

; ---------- analysis ----------
Analyze proc
    ; step 1: hp[i] = ecg[i] - average of 25 neighbours (removes drift)
    mov di, 0               ; DI = i
    mov thr, 0              ; thr = max of hp for now
AN1:
    mov si, di
    sub si, 12
    jns AN2
    mov si, 0
AN2:
    mov dx, di
    add dx, 12
    cmp dx, n
    jb  AN3
    mov dx, n
    dec dx
AN3:
    xor ax, ax              ; sum (fits: 25 * 1000)
    xor cx, cx              ; count
AN4:
    mov bx, si
    shl bx, 1
    add ax, ecg[bx]
    inc cx
    inc si
    cmp si, dx
    jle AN4
    cwd
    idiv cx
    mov bx, di
    shl bx, 1
    mov dx, ecg[bx]
    sub dx, ax
    mov hp[bx], dx
    cmp dx, thr
    jle AN5
    mov thr, dx
AN5:
    inc di
    cmp di, n
    jb  AN1
    ; step 2: threshold = 45% of max,  dead time = 0.3 s
    mov ax, thr
    mov cx, 45
    mul cx
    mov cx, 100
    div cx
    mov thr, ax
    mov ax, srate
    mov cx, 3
    mul cx
    mov cx, 10
    div cx
    mov refr, ax
    ; step 3: above threshold -> take the highest point in the window
    mov npk, 0
    mov si, 0
PK1:
    cmp si, n
    jae ST0
    mov bx, si
    shl bx, 1
    mov ax, hp[bx]
    cmp ax, thr
    jg  PK2
    inc si
    jmp PK1
PK2:
    mov di, si              ; DI = best index, AX = best value
    mov cx, refr
PK3:
    inc si
    dec cx
    jz  PK5
    cmp si, n
    jae PK5
    mov bx, si
    shl bx, 1
    cmp hp[bx], ax
    jle PK3
    mov ax, hp[bx]
    mov di, si
    jmp PK3
PK5:
    mov bx, npk
    cmp bx, 200
    jae ST0
    shl bx, 1
    mov peaks[bx], di
    inc npk
    mov si, di
    add si, refr
    jmp PK1
    ; step 4: R-R statistics
ST0:
    mov done, 1
    cmp npk, 2
    jb  ST9
    mov minrr, 0FFFFh
    mov maxrr, 0
    mov si, 2
    mov cx, npk
    dec cx
ST1:
    mov ax, peaks[si]
    sub ax, peaks[si-2]
    cmp ax, minrr
    jae ST2
    mov minrr, ax
ST2:
    cmp ax, maxrr
    jbe ST3
    mov maxrr, ax
ST3:
    add si, 2
    loop ST1
    mov bx, npk
    dec bx                  ; BX = number of intervals
    mov si, bx
    shl si, 1
    mov di, peaks[si]
    sub di, peaks           ; DI = last peak - first peak
    mov ax, di
    xor dx, dx
    div bx
    mov avgrr, ax
    call ToMs
    mov avgms, ax
    ; BPM = 60 * srate * intervals / span
    mov ax, srate
    mov cx, 60
    mul cx
    mul bx
    div di
    mov bpm, ax
ST9:
    ret
Analyze endp
end main
