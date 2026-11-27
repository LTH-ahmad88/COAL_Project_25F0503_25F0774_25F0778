[org 100h]

; MODULE 01 - Program Skeleton and Build Setup

ScreenWidth     equ 320
ScreenHeight    equ 200
FrameBytes      equ 64000
FrameWords      equ 32000
BufferParagraphs equ 4000
TileSize        equ 16
MapWidth        equ 60
MapHeight       equ 12
MapBytes        equ 720
WorldWidth      equ 960
WorldHeight     equ 192
MaxCamera       equ 640
CameraMiddle    equ 160
MaxPlayerX      equ 944
HUDHeight       equ 16
PlayerWidth     equ 16
HitboxInset     equ 2
HitboxWidth     equ 12
SmallHeight     equ 16
SuperHeight     equ 32
StartingTime    equ 300
StartingLives   equ 3
MaxLives        equ 99
MaxCoins        equ 100
EnemyCount      equ 8
EnemyRecordSize equ 12
WalkAccel       equ 48
Friction        equ 24
WalkLimit       equ 512
RunLimit        equ 896
Gravity         equ 96
JumpSpeed       equ -2176
JumpCutoff      equ -512
FallLimit       equ 1536
InvulnTicks     equ 37
ColourSky       equ 0
ColourBlack     equ 2
ColourWhite     equ 3
ColourHeart     equ 5
ScanEsc         equ 01h
ScanEnter       equ 1Ch
ScanPause       equ 19h
ScanShift       equ 2Ah
ScanSpace       equ 39h
ScanUp          equ 48h
ScanDown        equ 50h
ScanLeft        equ 4Bh
ScanRight       equ 4Dh
ScanC           equ 2Eh
ScanF1          equ 3Bh
ScanF2          equ 3Ch
start:
    cld
    mov ax, cs
    mov ds, ax
    mov es, ax

    ; Set up private stack and resize DOS memory block.
    cli
    mov ss, ax
    mov sp, StackTop
    sti
    ; Convert program size to 16-byte paragraphs.
    mov bx, StackTop
    add bx, 15
    mov cl, 4
    shr bx, cl
    mov ah, 4Ah
    int 21h
    jc SetupFailed

    ; Allocate 64,000 bytes for the frame buffer.
    mov ah, 48h
    mov bx, BufferParagraphs
    int 21h
    jc SetupFailed
    mov [BufferSegment], ax

    call InitVideo
    call SetModelPalette

    call InstallTimer
    call ClearKeyState
    call InstallKeyboard
    mov byte [KeyboardInstalled], 1
    mov byte [GameState], 0
    call SyncFrameClock

    jmp StateDispatch

SetupFailed:
    mov ax, 4C01h
    int 21h

; MODULE 02 - Video Mode and Colours

; InitVideo: Set VGA Mode 13h, 320 x 200 pixels
; Inputs: None
; Outputs: Graphics mode enabled
; Registers changed: None (AX is preserved)
InitVideo:
    push ax
    mov ax, 0013h
    int 10h
    pop ax
    ret

; RestoreTextMode: Restore 80 x 25 text mode before exit
; Inputs: None
; Outputs: Text mode enabled
; Registers changed: None (AX is preserved)
RestoreTextMode:
    push ax
    mov ax, 0003h
    int 10h
    pop ax
    ret

; SetModelPalette: Assign VGA colours to all models
; Inputs: ModelPalette (47 RGB triplets, DAC values 0..63)
; Outputs: VGA palette indices 0..46 configured
; Registers changed: None (AX, CX, DX, SI preserved)
SetModelPalette:
    push ax
    push cx
    push dx
    push si

    mov dx, 03C8h
    mov al, 0
    out dx, al

    mov dx, 03C9h
    mov si, ModelPalette
    mov cx, 141          ; 47 colours x 3 components

ModelPaletteLoop:
    mov al, [si]
    out dx, al
    inc si
    loop ModelPaletteLoop

    pop si
    pop dx
    pop cx
    pop ax
    ret

; PutPixel: draw one pixel into the off-screen frame buffer.
; Stack: X, Y, Colour. Outputs: pixel drawn if on screen. Registers: preserved.
PutPixel:
    push bp
    mov bp, sp
    push ax
    push bx
    push cx
    push di
    push es
    cmp word [bp+4], ScreenWidth
    jae PutPixel_Done
    cmp word [bp+6], ScreenHeight
    jae PutPixel_Done
    mov ax, [bp+6]
    mov bx, ax
    mov cl, 8
    shl ax, cl
    mov cl, 6
    shl bx, cl
    add ax, bx
    add ax, [bp+4]
    mov di, ax
    mov es, [BufferSegment]
    mov ax, [bp+8]
    mov [es:di], al
PutPixel_Done:
    pop es
    pop di
    pop cx
    pop bx
    pop ax
    pop bp
    ret 6

; FillRect: fill a rectangular region in the off-screen frame buffer.
; Stack: X,Y,Width,Height,Colour. Right/bottom clipping; nonnegative origin.
; Outputs: rectangle drawn. Registers: preserved.
FillRect:
    push bp
    mov bp, sp
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov bx, [bp+4]
    cmp bx, ScreenWidth
    jae FillRect_Done
    mov dx, [bp+6]
    cmp dx, 200
    jae FillRect_Done
    mov si, ScreenWidth
    sub si, bx
    cmp si, [bp+8]
    jbe FillRect_Width
    mov si, [bp+8]
FillRect_Width:
    mov ax, ScreenHeight
    sub ax, dx
    cmp ax, [bp+10]
    jbe FillRect_Height
    mov ax, [bp+10]
FillRect_Height:
    or ax, ax
    jz FillRect_Done
    or si, si
    jz FillRect_Done
    push ax
    mov ax, dx
    mov dx, ax
    mov cl, 8
    shl ax, cl
    mov cl, 6
    shl dx, cl
    add ax, dx
    add ax, bx
    mov di, ax
    pop dx
    mov es, [BufferSegment]
    mov ax, [bp+12]
    cld
FillRect_Row:
    mov cx, si
    rep stosb
    add di, ScreenWidth
    sub di, si
    dec dx
    jnz FillRect_Row
FillRect_Done:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret 10

; ShowColourTest: preview all 47 configured VGA colours on a grid.
; Inputs: none. Outputs: waits for a fresh IRQ1 key event. Registers: preserved.
ShowColourTest:
    push ax
    push bx
    push cx
    push dx
    push si
    call ClearBuffer
    xor si, si
    mov bx, 16
    mov dx, 32
ShowColourTest_Loop:
    push si
    push word [StackValue20]
    push word [StackValue28]
    push dx
    push bx
    call FillRect
    push word [StackValue3]
    push dx
    push bx
    call PutPixel
    inc si
    add bx, 36
    cmp bx, 304
    jb ShowColourTest_Next
    mov bx, 16
    add dx, 24
ShowColourTest_Next:
    cmp si, 47
    jb ShowColourTest_Loop
    mov si, ColourTestTitle
    mov dx, 010Bh
    mov bl, 2
    push bx
    push dx
    push si
    call PrintMenuText
    mov si, ColourTestHelp
    mov dx, 170Bh
    mov bl, 2
    push bx
    push dx
    push si
    call PrintMenuText
    call PresentBuffer
    mov byte [MenuAction], 0
    call ReadMenuAction
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

ColourTestTitle db 'VGA PALETTE TEST',0
ColourTestHelp db 'ANY KEY: TITLE',0

; MODULE 03 - Level Map and Tile Drawing

; DrawMap: Draw visible map tiles with smooth whole-pixel camera scrolling.
; Inputs: CameraX, LevelMap (game state). Outputs: rendered map in buffer.
; Registers changed: None.

DrawMap:
    push ax
    push bx
    push cx
    push dx
    push si
    push di

    mov ax, [CameraX]
    xor dx, dx
    mov bx, 16
    div bx                  ; AX = starting tile column; DX = pixel remainder
    mov si, LevelMap
    add si, ax
    mov ax, 0
    sub ax, dx
    mov [MapStartX], ax     ; -0..-15
    mov word [VisibleColumns], 20
    cmp dx, 0
    je DrawMap_NoExtra
    mov word [VisibleColumns], 21
DrawMap_NoExtra:
    xor dx, dx              ; Pixel Y
    mov bx, MapHeight       ; 12 map rows

DrawMap_Row:
    mov di, [MapStartX]     ; Pixel X may be negative
    mov cx, [VisibleColumns]

DrawMap_Column:
    xor ax, ax
    mov al, [si]
    or al, al
    jz DrawMap_NextTile
    push ax
    push dx
    push di
    call DrawTile
DrawMap_NextTile:
    inc si
    add di, 16
    loop DrawMap_Column

    mov ax, MapWidth
    sub ax, [VisibleColumns]
    add si, ax
    add dx, 16
    dec bx
    jnz DrawMap_Row

    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; DrawTile: Draw one 16x16 tile selected by its LevelMap tile code.
; Inputs (stack): X, Y, Tile Code
; Outputs: Draws selected tile by calling DrawModel.
; Registers changed: None
DrawTile:
    push bp
    mov bp, sp
    push ax
    push bx

    mov bx, [bp+8]             ; Tile code
    cmp bx, 18
    ja DrawTile_Done           ; Ignore invalid tile codes
    shl bx, 1                  ; Each model address occupies one word
    mov bx, [TileModelTable+bx]
    or bx, bx
    jz DrawTile_Done           ; Sky is already cleared

    cmp word [bp+8], 1
    jne DrawTile_CheckFlag
    cmp word [bp+6], 160       ; Grass only on row 10
    je DrawTile_Draw
    mov bx, GroundBodyModel
    jmp DrawTile_Draw
DrawTile_CheckFlag:
    cmp word [bp+8], 12
    jne DrawTile_Draw
    cmp word [bp+6], 32        ; Flag top only on row 2
    jne DrawTile_Draw
    mov bx, FlagTopModel
DrawTile_Draw:
    push word [StackValue0]
    push bx
    push word [StackValue16]
    push word [bp+6]
    push word [bp+4]
    call DrawModel
DrawTile_Done:
    pop bx
    pop ax
    pop bp
    ret 6

; ResetMap: Copy original tile map into working map.
; Inputs: OriginalLevelMap
; Outputs: LevelMap
; Registers changed: none
ResetMap:
    push cx
    push si
    push di
    push es
    push ds
    pop es
    mov si, OriginalLevelMap
    mov di, LevelMap
    mov cx, MapBytes
    cld
    rep movsb
    pop es
    pop di
    pop si
    pop cx
    ret

; GetTile: Convert world pixel coordinates to tile index and code.
; Inputs: stack X,Y
; Outputs: BX=index or FFFFh, AL=tile
; Registers changed: AX,BX
GetTile:
    push bp
    mov bp, sp
    push cx
    push dx
    mov ax, [bp+6]
    cmp ax, WorldHeight
    jae GetTile_Outside
    cmp word [bp+4], WorldWidth
    jae GetTile_Outside
    mov cl, 4
    shr ax, cl
    mov cx, MapWidth
    mul cx
    mov bx, ax
    mov ax, [bp+4]
    mov cl, 4
    shr ax, cl
    add bx, ax
    mov al, [LevelMap+bx]
    jmp GetTile_Done
GetTile_Outside:
    mov bx, 0FFFFh
    xor al, al
GetTile_Done:
    pop dx
    pop cx
    pop bp
    ret 4

; MODULE 04 - Models (Sprites in the Manual)

; DrawModel: Draw a clipped, 16px-wide model into the frame buffer.
; Stack inputs: X(screen signed), Y(screen signed), Height, ModelAddress, Flags.
; Transparent palette index 0 is skipped. Registers preserved.
DrawModel:
    push bp
    mov bp, sp
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov si, [bp+10]
    mov es, [BufferSegment]
    mov bx, [bp+6]
    mov dx, [bp+8]
    or dx, dx
    jz DrawModel_Done
DrawModel_Row:
    cmp bx, 0
    jl DrawModel_SkipRow
    cmp bx, ScreenHeight
    jae DrawModel_SkipRow
    push dx                    ; Save remaining row count
    mov ax, bx
    mov cx, ScreenWidth
    mul cx
    add ax, [bp+4]
    mov di, ax
    push bx                    ; Save screen row
    mov bx, [bp+4]
    mov cx, PlayerWidth
    mov dx, 1                  ; Source step for normal rendering
    test word [bp+12], 1
    jz DrawModel_Column
    mov dx, -1                 ; Source step for mirroring
    add si, PlayerWidth-1
DrawModel_Column:
    mov al, [si]
    cmp bx, 0
    jl DrawModel_SkipColumn
    cmp bx, ScreenWidth
    jae DrawModel_SkipColumn
    or al, al
    jz DrawModel_SkipColumn
    mov [es:di], al
DrawModel_SkipColumn:
    add si, dx                 ; Advance source pixel
    inc di
    inc bx
    loop DrawModel_Column
    cmp dx, 1
    je DrawModel_RowFinished
    add si, PlayerWidth+1      ; base-1 to next row base+16
DrawModel_RowFinished:
    pop bx
    pop dx
    jmp DrawModel_NextRow
DrawModel_SkipRow:
    add si, PlayerWidth
DrawModel_NextRow:
    inc bx
    dec dx
    jnz DrawModel_Row
DrawModel_Done:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret 10

; SelectPlayerModel: Choose standing, walking or jumping artwork.
; Inputs: hero state
; Outputs: AX=model address
; Registers changed: AX
SelectPlayerModel:
    push bx
    xor bx, bx
    cmp word [PlayerHeight], SuperHeight
    jne SelectPose_Air
    add bx, 6
SelectPose_Air:
    cmp byte [GameState], 3
    je SelectPose_Jump
    cmp byte [Grounded], 0
    je SelectPose_Jump
    cmp word [VelocityX], 0
    je SelectPose_Read
    test word [TimerTicks], 4
    jz SelectPose_Read
    add bx, 2
    jmp SelectPose_Read
SelectPose_Jump:
    add bx, 4
SelectPose_Read:
    mov ax, [PlayerPoseTable+bx]
    pop bx
    ret

; MODULE 05 - Frame Buffer and Block Operations

; ClearBuffer: Clear complete frame buffer to sky and bottom strip.
; Inputs: BufferSegment
; Outputs: buffer pixels
; Registers changed: none
ClearBuffer:
    push ax
    push cx
    push di
    push es
    mov es, [BufferSegment]
    xor di, di
    xor ax, ax
    mov cx, WorldHeight*ScreenWidth/2
    cld
    rep stosw
    mov ax, 0202h        ; rows 192..199 stay black
    mov cx, 1280
    rep stosw
    pop es
    pop di
    pop cx
    pop ax
    ret

; PresentBuffer: Copy entire finished frame to VGA.
; Inputs: BufferSegment
; Outputs: VGA pixels
; Registers changed: none
PresentBuffer:
    push ax
    push cx
    push si
    push di
    push ds
    push es
    mov ax, [BufferSegment]
    mov ds, ax
    mov ax, 0A000h
    mov es, ax
    xor si, si
    xor di, di
    mov cx, FrameWords
    cld
    rep movsw
    pop es
    pop ds
    pop di
    pop si
    pop cx
    pop ax
    ret

; RenderFrame: Draw all visible objects and HUD, then present.
; Inputs: game state
; Outputs: VGA frame
; Registers changed: none
RenderFrame:
    push ax
    push bx
    push cx
    push dx
    push si
    call ClearBuffer
    call DrawMap
    mov si, EnemyTable
    mov cx, 8
RenderFrame_Enemy:
    mov ax, [si]
    sub ax, [CameraX]
    cmp ax, -16
    jle RenderFrame_NextEnemy
    cmp ax, ScreenWidth
    jge RenderFrame_NextEnemy
    cmp byte [si+7], 0
    je RenderFrame_NextEnemy
    xor bx, bx
    mov bl, [si+6]             ; Enemy type
    cmp bl, 6
    jbe RenderFrame_ModelIndex
    xor bx, bx                 ; Preserve shell fallback
RenderFrame_ModelIndex:
    shl bx, 1
    push word [StackValue0]
    push word [EnemyModelTable+bx]
    mov bx, 16
    mov dx, [si+2]
    cmp byte [si+6], 5
    jne RenderFrame_EnemyY
    mov bx, 8                  ; Flattened Goomba
    add dx, 8
RenderFrame_EnemyY:
    push bx
    push dx
    push ax                    ; Screen X computed above
    call DrawModel
RenderFrame_NextEnemy:
    add si, 12
    loop RenderFrame_Enemy
    cmp byte [CoinPopTimer], 0
    je RenderFrame_NoPop
    push word [StackValue0]
    push word [StackAddressCoinModel]
    push word [StackValue16]
    push word [CoinPopY]
    mov ax, [CoinPopX]
    sub ax, [CameraX]
    push ax
    call DrawModel
RenderFrame_NoPop:
    cmp byte [HidePlayer], 0
    jne RenderFrame_Show
    cmp byte [Invulnerable], 0
    je RenderFrame_Player
    test byte [Invulnerable], 1
    jnz RenderFrame_Show
RenderFrame_Player:
    xor ax, ax
    mov al, [FacingLeft]
    push ax
    call SelectPlayerModel
    push ax
    push word [PlayerHeight]
    push word [PlayerY]
    mov ax, [PlayerX]
    sub ax, [CameraX]
    push ax
    call DrawModel
RenderFrame_Show:
    call DrawHUD
    call PresentBuffer
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; MODULE 06 - Camera and Scrolling

; Pixel-based one-way scrolling. CameraX never decreases except on reset.
; UpdateCamera: Follow Mario to the right and clamp camera position.
; Inputs: PlayerX, CameraX
; Outputs: CameraX
; Registers changed: none
UpdateCamera:
    push ax
    mov ax, [PlayerX]
    cmp ax, CameraMiddle
    jbe UpdateCamera_Done
    sub ax, CameraMiddle
    cmp ax, MaxCamera
    jbe UpdateCamera_WithinLimit
    mov ax, MaxCamera
UpdateCamera_WithinLimit:
    cmp ax, [CameraX]
    jbe UpdateCamera_Done
    mov [CameraX], ax
UpdateCamera_Done:
    pop ax
    ret

; MODULE 07 - Keyboard Interrupt Handler

; ReleaseGameKeyboard: Restore keyboard interrupt if installed.
; Inputs: KeyboardInstalled
; Outputs: original keyboard restored
; Registers changed: none
ReleaseGameKeyboard:
    cmp byte [KeyboardInstalled], 0
    je ReleaseGameKeyboard_Done
    call RestoreKeyboard
    mov byte [KeyboardInstalled], 0
ReleaseGameKeyboard_Done:
    ret

; ClearKeyState: Clear all 128 key-state bytes before installing IRQ1.
; Inputs: None. Outputs: key-state table cleared. Registers: preserved.

ClearKeyState:
    push ax
    push cx
    push di
    push es
    push ds
    pop es
    mov di, KeyStateTable
    xor ax, ax
    mov cx, 64
    cld
    rep stosw
    pop es
    pop di
    pop cx
    pop ax
    ret

; InstallKeyboard: Save and replace INT 09h vector.
; Inputs: none
; Outputs: saved vector and active handler
; Registers changed: none
InstallKeyboard:
    push ax
    push bx
    push dx
    push es
    mov ax, 3509h
    int 21h
    mov [OldKeyboardOffset], bx
    mov [OldKeyboardSegment], es
    push ds
    push cs
    pop ds
    mov dx, KeyboardISR
    mov ax, 2509h
    int 21h
    pop ds
    pop es
    pop dx
    pop bx
    pop ax
    ret

; RestoreKeyboard: Restore saved INT 09h vector.
; Inputs: saved vector
; Outputs: original IRQ1 handler
; Registers changed: none
RestoreKeyboard:
    push ax
    push dx
    push ds
    mov dx, [OldKeyboardOffset]
    mov ax, [OldKeyboardSegment]
    mov ds, ax
    mov ax, 2509h
    int 21h
    pop ds
    pop dx
    pop ax
    ret

; Read hardware scan codes (including break/release codes).
; E0 prefix is ignored: Up=48h, Left=4Bh, Right=4Dh, Space=39h.
; No DOS/BIOS calls inside the hardware interrupt handler.
; KeyboardISR: Update held scan codes and one-shot events; acknowledge IRQ.
; Inputs: hardware interrupt
; Outputs: key state and events
; Registers changed: none
KeyboardISR:
    push ax
    push bx
    push dx
    push ds
    push cs
    pop ds
    in al, 60h
    cmp al, 0E0h
    jne KeyboardISR_CheckE1
    jmp KeyboardISR_Ack
KeyboardISR_CheckE1:
    cmp al, 0E1h
    je KeyboardISR_Ack
    mov dl, al
    and al, 7Fh
    xor bx, bx
    mov bl, al
    test dl, 80h
    jnz KeyboardISR_Release
    ; Ignore repeated key presses for one-shot events.
    cmp byte [KeyStateTable+bx], 0
    jne KeyboardISR_Ack
    mov byte [KeyStateTable+bx], 1
    mov [MenuAction], al
    cmp al, ScanLeft
    jne KeyboardISR_Right
    mov byte [LastDirection], -1
    jmp KeyboardISR_Ack
KeyboardISR_Right:
    cmp al, ScanRight
    jne KeyboardISR_Pause
    mov byte [LastDirection], 1
    jmp KeyboardISR_Ack
KeyboardISR_Pause:
    cmp al, ScanPause
    jne KeyboardISR_Enter
    mov byte [PausePressed], 1
    jmp KeyboardISR_Ack
KeyboardISR_Enter:
    cmp al, ScanEnter
    jne KeyboardISR_DebugTime
    mov byte [EnterPressed], 1
    jmp KeyboardISR_Ack
KeyboardISR_DebugTime:
    cmp al, ScanF1
    jne KeyboardISR_DebugCoins
    cmp byte [GameState], 1
    jne KeyboardISR_Ack
    mov byte [DebugTimePressed], 1
    jmp KeyboardISR_Ack
KeyboardISR_DebugCoins:
    cmp al, ScanF2
    jne KeyboardISR_Ack
    cmp byte [GameState], 1
    jne KeyboardISR_Ack
    mov byte [DebugCoinsPressed], 1
    jmp KeyboardISR_Ack
KeyboardISR_Release:
    mov byte [KeyStateTable+bx], 0
KeyboardISR_Ack:
    in al, 61h
    mov ah, al
    or al, 80h
    out 61h, al
    mov al, ah
    out 61h, al
    mov al, 20h
    out 20h, al
    pop ds
    pop dx
    pop bx
    pop ax
    iret

; MODULE 08 - Timer and Game Clock

; INT 1Ch hook: BIOS invokes it at the normal 18.2065 Hz PIT rate.
; Chain to the old hook. Do not send EOI: BIOS IRQ0 owns that.
; InstallTimer: Save and replace INT 1Ch vector.
; Inputs: none
; Outputs: old vector and installed hook
; Registers changed: none
InstallTimer:
    push ax
    push bx
    push dx
    push es
    mov ax, 351Ch
    int 21h
    mov [OldTimerOffset], bx
    mov [OldTimerSegment], es
    mov dx, TimerISR
    mov ax, 251Ch
    int 21h
    pop es
    pop dx
    pop bx
    pop ax
    ret

; RestoreTimer: Restore saved INT 1Ch vector.
; Inputs: saved vector
; Outputs: BIOS timer hook restored
; Registers changed: none
RestoreTimer:
    push ax
    push dx
    push ds
    mov dx, [OldTimerOffset]
    mov ax, [OldTimerSegment]
    mov ds, ax
    mov ax, 251Ch
    int 21h
    pop ds
    pop dx
    pop ax
    ret

; TimerISR: Increment timer ticks and chain to previous handler.
; Inputs: interrupt context
; Outputs: tick count
; Registers changed: none; flags restored before chaining
TimerISR:
    pushf
    inc word [cs:TimerTicks]
    popf
    jmp far [cs:OldTimerOffset]

; SyncFrameClock: Synchronize tick baseline.
; Inputs: TimerTicks
; Outputs: LastTick
; Registers changed: none
SyncFrameClock:
    push ax
    mov ax, [TimerTicks]
    mov [LastTick], ax
    pop ax
    ret

; WaitFrame: Wait for a timer tick and measure elapsed ticks.
; Inputs: LastTick, TimerTicks
; Outputs: FrameElapsed, LastTick
; Registers changed: none
WaitFrame:
    push ax
    push dx
WaitFrame_Check:
    mov ax, [TimerTicks]
    mov dx, ax
    sub dx, [LastTick]
    jz WaitFrame_Check
    mov [LastTick], ax
    mov [FrameElapsed], dx
    pop dx
    pop ax
    ret

; Elapsed PIT input clocks: one tick = 65536, one second ~1193182.
; 1193182 = 18*65536 + 13534. Clock advances only in PLAYING.
; UpdateGameClock: Convert elapsed PIT clocks to whole seconds.
; Inputs: FrameElapsed and clock state
; Outputs: TimeLeft, death flag
; Registers changed: none
UpdateGameClock:
    push ax
    mov ax, [FrameElapsed]
    add [ClockPhaseHigh], ax
ClockCheckSecond:
    cmp word [TimeLeft], 0
    je ClockExpired
    cmp word [ClockPhaseHigh], 18
    jb ClockDone
    ja ClockSubtractSecond
    cmp word [ClockPhaseLow], 13534
    jb ClockDone
ClockSubtractSecond:
    sub word [ClockPhaseLow], 13534
    sbb word [ClockPhaseHigh], 18
    dec word [TimeLeft]
    jmp ClockCheckSecond
ClockExpired:
    mov byte [DeadFlag], 1
    mov byte [Health], 0
ClockDone:
    pop ax
    ret

; State delays use timer ticks, not CPU speed.
; CountStateTicks: Subtract elapsed ticks from state countdown.
; Inputs: FrameElapsed, StateTicks
; Outputs: StateTicks
; Registers changed: none
CountStateTicks:
    push ax
    mov ax, [FrameElapsed]
    cmp ax, [StateTicks]
    jb CountStateTicks_Subtract
    mov word [StateTicks], 0
    jmp CountStateTicks_Done
CountStateTicks_Subtract:
    sub [StateTicks], ax
CountStateTicks_Done:
    pop ax
    ret

; MODULE 09 - Player Movement and Physics

; UpdatePlayer: Apply controls and collision-aware physics for one timer step.
; Inputs: key state and hero state. Outputs: position, speed, health/death.
; Registers changed: None.

UpdatePlayer:
    push ax
    cmp byte [Invulnerable], 0
    je UpdatePlayer_SaveFeet
    dec byte [Invulnerable]
UpdatePlayer_SaveFeet:
    mov ax, [PlayerY]
    add ax, [PlayerHeight]
    mov [PreviousFeet], ax
    call UpdateGrounded
    cmp byte [KeyStateTable+ScanSpace], 0
    je UpdatePlayer_Released
    cmp byte [JumpLatch], 0
    jne UpdatePlayer_Move
    mov byte [JumpLatch], 1
    cmp byte [Grounded], 0
    je UpdatePlayer_Move
    mov word [VelocityY], JumpSpeed ; 8.5 px/frame: higher and longer held jump
    mov byte [Grounded], 0
    jmp UpdatePlayer_Move
UpdatePlayer_Released:
    mov byte [JumpLatch], 0
    cmp word [VelocityY], JumpCutoff
    jge UpdatePlayer_Move
    mov word [VelocityY], JumpCutoff
UpdatePlayer_Move:
    call MoveHorizontal
    call UpdateGrounded
    call MoveVertical
    cmp word [PlayerY], WorldHeight
    jb UpdatePlayer_Done
    mov byte [Health], 0
    mov byte [DeadFlag], 1
UpdatePlayer_Done:
    pop ax
    ret

; X uses a whole-pixel word plus fraction byte (960px does not fit in a 16-bit 8.8 word).
; MoveHorizontal: Integrate horizontal fixed-point velocity with tile collision.
; Inputs: key and hero state
; Outputs: hero X, X fraction, speed and facing
; Registers changed: none
MoveHorizontal:
    push ax
    push bx
    push cx
    push dx
    push si
    mov bx, [VelocityX]
    mov al, [KeyStateTable+ScanRight]
    sub al, [KeyStateTable+ScanLeft]
    jnz MoveHorizontal_ChooseDirection
    cmp byte [KeyStateTable+ScanLeft], 0
    je MoveHorizontal_Friction
    mov al, [LastDirection]
    or al, al
    jz MoveHorizontal_Friction
MoveHorizontal_ChooseDirection:
    js MoveHorizontal_Left
    cmp bx, 0
    jge MoveHorizontal_AccelerateRight
    add bx, WalkAccel
MoveHorizontal_AccelerateRight:
    mov byte [FacingLeft], 0
    add bx, WalkAccel
    jmp MoveHorizontal_Clamp
MoveHorizontal_Left:
    cmp bx, 0
    jle MoveHorizontal_AccelerateLeft
    sub bx, WalkAccel
MoveHorizontal_AccelerateLeft:
    mov byte [FacingLeft], 1
    sub bx, WalkAccel
    jmp MoveHorizontal_Clamp
MoveHorizontal_Friction:
    cmp bx, 0
    je MoveHorizontal_Clamp
    jl MoveHorizontal_FrictionLeft
    sub bx, Friction
    jns MoveHorizontal_Clamp
    xor bx, bx
    jmp MoveHorizontal_Clamp
MoveHorizontal_FrictionLeft:
    add bx, Friction
    jle MoveHorizontal_Clamp
    xor bx, bx
MoveHorizontal_Clamp:
    mov dx, WalkLimit
    cmp byte [KeyStateTable+ScanShift], 0
    je MoveHorizontal_Max
    mov dx, RunLimit
MoveHorizontal_Max:
    cmp bx, dx
    jle MoveHorizontal_Min
    mov bx, dx
MoveHorizontal_Min:
    not dx
    inc dx
    cmp bx, dx
    jge MoveHorizontal_Integrate
    mov bx, dx
MoveHorizontal_Integrate:
    mov [VelocityX], bx
    xor ax, ax
    mov al, [PlayerXFrac]
    add ax, bx
    mov [PlayerXFrac], al
    mov cl, 8
    sar ax, cl
    or ax, ax
    jz MoveHorizontal_Done
    mov dx, 1
    jns MoveHorizontal_Steps
    not dx
    inc dx
    not ax
    inc ax
MoveHorizontal_Steps:
    mov si, ax
MoveHorizontal_Step:
    mov bx, [PlayerX]
    add bx, dx
    cmp bx, [CameraX]
    jb MoveHorizontal_Blocked
    cmp bx, MaxPlayerX
    ja MoveHorizontal_Blocked
    push word [PlayerY]
    push bx
    call CanOccupy
    or al, al
    jz MoveHorizontal_Blocked
    mov [PlayerX], bx
    dec si
    jz MoveHorizontal_Done
    jmp MoveHorizontal_Step
MoveHorizontal_Blocked:
    mov word [VelocityX], 0
    mov byte [PlayerXFrac], 0
MoveHorizontal_Done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; MoveVertical: Integrate vertical velocity and resolve head/floor collision.
; Inputs: hero state
; Outputs: position, velocity, block effects
; Registers changed: none
MoveVertical:
    push ax
    push bx
    push cx
    push dx
    push si
    cmp byte [Grounded], 1
    jne MoveVertical_Gravity
    cmp word [VelocityY], 0
    jne MoveVertical_Gravity
    jmp MoveVertical_Done
MoveVertical_Gravity:
    add word [VelocityY], Gravity
    cmp word [VelocityY], FallLimit
    jle MoveVertical_Integrate
    mov word [VelocityY], FallLimit
MoveVertical_Integrate:
    mov ax, [PlayerYFP]
    add ax, [VelocityY]
    cmp word [VelocityY], 0
    jge MoveVertical_Target
    cmp ax, 0F000h
    jb MoveVertical_Target
    mov ax, 4096
    cmp byte [PendingGrowth], 0
    je MoveVertical_Target
    xor ax, ax              ; lower hitbox can reach Y=16 while visual top is 0
MoveVertical_Target:
    mov [TargetYFP], ax
    mov cl, 8
    shr ax, cl
    mov [TargetY], ax
    mov si, [PlayerY]
    cmp si, ax
    je MoveVertical_Commit
    mov dx, 1                 ; Falling: step down one pixel
    jb MoveVertical_Step
    mov dx, -1                ; Rising: step up one pixel
MoveVertical_Step:
    add si, dx
    push si
    push word [PlayerX]
    call CanOccupy
    or al, al
    jz MoveVertical_Blocked
    mov [PlayerY], si
    cmp si, [TargetY]
    jne MoveVertical_Step
    jmp MoveVertical_Commit
MoveVertical_Blocked:
    cmp dx, 0
    jg MoveVertical_Land
    cmp byte [PendingGrowth], 0
    je MoveVertical_HitHead
    add si, SmallHeight
MoveVertical_HitHead:
    push si
    mov ax, [PlayerX]
    add ax, 8
    push ax
    call HitBlock
    jmp MoveVertical_Stop
MoveVertical_Land:
    mov byte [Grounded], 1
    mov byte [StompChain], 0
MoveVertical_Stop:
    mov word [VelocityY], 0
    mov ax, [PlayerY]
    mov cl, 8
    shl ax, cl
    mov [PlayerYFP], ax
    jmp MoveVertical_Done
MoveVertical_Commit:
    mov ax, [TargetYFP]
    mov [PlayerYFP], ax
MoveVertical_Done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; BouncePlayer: Bounce Mario upward after a stomp.
; Inputs: stack target entity pointer
; Outputs: hero position and velocity
; Registers changed: none
BouncePlayer:
    push bp
    mov bp, sp
    push si
    mov si, [bp+4]
    push ax
    push cx
    mov ax, [si+2]
    sub ax, [PlayerHeight]
    mov [PlayerY], ax
    mov cl, 8
    shl ax, cl
    mov [PlayerYFP], ax
    mov word [VelocityY], -768
    cmp byte [KeyStateTable+ScanSpace], 0
    je BouncePlayer_Done
    mov word [VelocityY], -1280
BouncePlayer_Done:
    mov byte [Grounded], 0
    pop cx
    pop ax
    pop si
    pop bp
    ret 2

; MODULE 10 - Collision Detection

; CanOccupy: Test the hero hitbox at a candidate location.
; Inputs: stack X,Y; hero form
; Outputs: AX=1 free / 0 blocked
; Registers changed: AX
CanOccupy:
    push bp
    mov bp, sp
    push bx
    push cx
    push dx
    mov dx, [bp+6]
    mov cx, [PlayerHeight]
    cmp byte [PendingGrowth], 0
    je CanOccupy_CheckTop
    add dx, SmallHeight
    mov cx, SmallHeight
CanOccupy_CheckTop:
    cmp dx, HUDHeight
    jl CanOccupy_Blocked
    mov bx, [bp+4]
    add bx, HitboxInset
    push cx
    push dx
    mov ax, bx
    add ax, HitboxWidth-1
    push ax
    push bx
    call MapRectangleClear
    jmp CanOccupy_Done
CanOccupy_Blocked:
    xor ax, ax
CanOccupy_Done:
    pop dx
    pop cx
    pop bx
    pop bp
    ret 4

; MapRectangleClear: Check both horizontal edges at each intersected tile row.
; Inputs: stack left X, right X (inclusive), top Y, height (16 or 32).
; Outputs: AX=1 clear / 0 blocked. Other registers preserved.
MapRectangleClear:
    push bp
    mov bp, sp
    push cx
    push dx
    mov dx, [bp+8]
    mov cx, [bp+10]
MapRectangleClear_Row:
    push dx
    push word [bp+4]
    call IsSolidTile
    or al, al
    jnz MapRectangleClear_Blocked
    push dx
    push word [bp+6]
    call IsSolidTile
    or al, al
    jnz MapRectangleClear_Blocked
    cmp cx, 1
    je MapRectangleClear_Free
    cmp cx, TileSize
    jbe MapRectangleClear_Last
    add dx, TileSize
    sub cx, TileSize
    jmp MapRectangleClear_Row
MapRectangleClear_Last:
    add dx, cx
    dec dx
    mov cx, 1
    jmp MapRectangleClear_Row
MapRectangleClear_Free:
    mov ax, 1
    jmp MapRectangleClear_Done
MapRectangleClear_Blocked:
    xor ax, ax
MapRectangleClear_Done:
    pop dx
    pop cx
    pop bp
    ret 8

; IsSolidTile: Check whether the tile at a point is solid.
; Inputs: stack X,Y
; Outputs: AX=1 solid / 0 not solid
; Registers changed: AX
IsSolidTile:
    push bp
    mov bp, sp
    push bx
    push word [bp+6]
    push word [bp+4]
    call GetTile
    cmp al, 1
    jb IsSolidTile_No
    cmp al, 10
    jbe IsSolidTile_Yes
    cmp al, 13
    jb IsSolidTile_No
    cmp al, 18
    jbe IsSolidTile_Yes
IsSolidTile_No:
    xor ax, ax
    jmp IsSolidTile_Done
IsSolidTile_Yes:
    mov ax, 1
IsSolidTile_Done:
    pop bx
    pop bp
    ret 4

; UpdateGrounded: Probe the surface below Mario.
; Inputs: hero state
; Outputs: Grounded, StompChain
; Registers changed: none
UpdateGrounded:
    push ax
    push bx
    mov byte [Grounded], 0
    mov bx, [PlayerY]
    inc bx
    push bx
    push word [PlayerX]
    call CanOccupy
    or al, al
    jnz UpdateGrounded_Done
    cmp word [VelocityY], 0
    jl UpdateGrounded_Done
    mov byte [Grounded], 1
    mov byte [StompChain], 0
UpdateGrounded_Done:
    pop bx
    pop ax
    ret

; EntityCanOccupy: Check whether a 16x16 entity fits in the map.
; Inputs: stack X,Y
; Outputs: AX=1 free / 0 blocked
; Registers changed: AX
EntityCanOccupy:
    push bp
    mov bp, sp
    push word [StackValue16]
    push word [bp+6]
    mov ax, [bp+4]
    add ax, TileSize-1
    push ax
    push word [bp+4]
    call MapRectangleClear
    pop bp
    ret 4
; EntityOverlap: Test rectangle overlap against an entity record.
; Inputs: stack candidate X,Y, target pointer
; Outputs: AX=1 overlap / 0 clear
; Registers changed: AX
EntityOverlap:
    push bp
    mov bp, sp
    push bx
    push dx
    push di
    mov bx, [bp+4]
    mov dx, [bp+6]
    mov di, [bp+8]
    mov ax, bx
    add ax, 16
    cmp ax, [di]
    jle EntityOverlap_No
    mov ax, [di]
    add ax, 16
    cmp ax, bx
    jle EntityOverlap_No
    mov ax, dx
    add ax, 16
    cmp ax, [di+2]
    jle EntityOverlap_No
    mov ax, [di+2]
    add ax, 16
    cmp ax, dx
    jle EntityOverlap_No
    mov ax, 1
    jmp EntityOverlap_Done
EntityOverlap_No:
    xor ax, ax
EntityOverlap_Done:
    pop di
    pop dx
    pop bx
    pop bp
    ret 6
; Rectangular contact after movement. Stomps take precedence over side damage.
; ResolveContacts: Resolve hero contact with enemies, shells and mushrooms.
; Inputs: hero and entity state
; Outputs: damage, score, growth, bounce
; Registers changed: none
ResolveContacts:
    push ax
    push bx
    push cx
    push dx
    push si
    cmp byte [DeadFlag], 0
    je ResolveContacts_CheckEntities
    jmp ResolveContacts_Done
ResolveContacts_CheckEntities:
    mov si, EnemyTable
    mov cx, 8
ResolveContacts_Loop:
    cmp byte [si+7], 0
    jne ResolveContacts_CheckType
    jmp ResolveContacts_Next
ResolveContacts_CheckType:
    cmp byte [si+6], 5
    jne ResolveContacts_CheckRightEdge
    jmp ResolveContacts_Next
ResolveContacts_CheckRightEdge:
    mov ax, [PlayerX]
    add ax, HitboxInset+HitboxWidth
    cmp ax, [si]
    ja ResolveContacts_CheckLeftEdge
    jmp ResolveContacts_Next
ResolveContacts_CheckLeftEdge:
    mov ax, [si]
    add ax, 16-HitboxInset
    cmp ax, [PlayerX]
    ja ResolveContacts_CheckBottomEdge
    jmp ResolveContacts_Next
ResolveContacts_CheckBottomEdge:
    mov ax, [PlayerY]
    add ax, [PlayerHeight]
    cmp ax, [si+2]
    ja ResolveContacts_CheckTopEdge
    jmp ResolveContacts_Next
ResolveContacts_CheckTopEdge:
    mov ax, [si+2]
    add ax, 16
    cmp ax, [PlayerY]
    ja ResolveContacts_CheckMushroom
    jmp ResolveContacts_Next
ResolveContacts_CheckMushroom:
    cmp byte [si+6], 6
    jne ResolveContacts_CheckShell
    jmp ResolveContacts_Mushroom
ResolveContacts_CheckShell:
    cmp byte [si+6], 3
    je ResolveContacts_Kick
    cmp byte [si+10], 0
    je ResolveContacts_CheckDescent
    jmp ResolveContacts_Next
ResolveContacts_CheckDescent:
    cmp word [VelocityY], 0
    jg ResolveContacts_CheckPreviousFeet
    jmp ResolveContacts_Hurt
ResolveContacts_CheckPreviousFeet:
    mov ax, [si+2]
    add ax, 8
    cmp [PreviousFeet], ax
    jbe ResolveContacts_Stomp
    jmp ResolveContacts_Hurt
ResolveContacts_Stomp:
    ; Stomp: flatten, transform or stop shell and bounce.
    cmp byte [si+6], 1
    jne ResolveContacts_Shell
    mov byte [si+6], 5
    mov byte [si+9], 18
    jmp ResolveContacts_Bounce
ResolveContacts_Shell:
    mov byte [si+6], 3
    mov word [si+4], 0
ResolveContacts_Bounce:
    call AwardStomp
    push si
    call BouncePlayer
    jmp ResolveContacts_Next
ResolveContacts_Kick:
    mov byte [si+6], 4
    mov byte [si+10], 8
    mov word [si+4], 1
    mov ax, [PlayerX]
    cmp ax, [si]
    jbe ResolveContacts_KickAward
    mov word [si+4], -1
ResolveContacts_KickAward:
    push word [StackValue400]
    call AddScore
    push si
    call ShellHitsEnemies
    cmp word [VelocityY], 0
    jg ResolveContacts_CheckKickStomp
    jmp ResolveContacts_Next
ResolveContacts_CheckKickStomp:
    mov ax, [si+2]
    add ax, 8
    cmp [PreviousFeet], ax
    jbe ResolveContacts_BounceAfterKick
    jmp ResolveContacts_Next
ResolveContacts_BounceAfterKick:
    push si
    call BouncePlayer
    jmp ResolveContacts_Next
ResolveContacts_Mushroom:
    mov byte [si+7], 0
    push word [StackValue1000]
    call AddScore
    cmp byte [Health], 2
    jne ResolveContacts_GrowMario
    jmp ResolveContacts_Next
ResolveContacts_GrowMario:
    ; Grow Mario while keeping his feet in place.
    mov byte [Health], 2
    mov word [PlayerHeight], SuperHeight
    sub word [PlayerY], SmallHeight
    sub word [PlayerYFP], 4096
    mov byte [PendingGrowth], 0
    push word [PlayerY]
    push word [PlayerX]
    call CanOccupy
    or al, al
    jnz ResolveContacts_Next
    ; Find nearby clearance if growth is blocked.
    call FindGrowthSpace
    or al, al
    jnz ResolveContacts_Next
    ; Use the lower hitbox until full clearance is available.

    mov byte [PendingGrowth], 1
    jmp ResolveContacts_Next

ResolveContacts_Hurt:
    cmp byte [Invulnerable], 0
    jne ResolveContacts_Next
    cmp byte [Health], 2
    jne ResolveContacts_Death
    mov byte [Health], 1
    mov byte [PendingGrowth], 0
    mov word [PlayerHeight], SmallHeight
    add word [PlayerY], SmallHeight
    add word [PlayerYFP], 4096
    mov byte [Invulnerable], InvulnTicks
    jmp ResolveContacts_Next
ResolveContacts_Death:
    mov byte [Health], 0
    mov byte [DeadFlag], 1
    jmp ResolveContacts_Done
ResolveContacts_Next:
    add si, 12
    dec cx
    jz ResolveContacts_FinishScan
    jmp ResolveContacts_Loop
ResolveContacts_FinishScan:
    call TryPendingGrowth
ResolveContacts_Done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
; Flag occupies column 58, rows 2..8. Overlap tests use world pixels.
; CheckFlagContact: Detect pole overlap and enter win sequence with zone score.
; Inputs: hero and game state
; Outputs: win state and score
; Registers changed: none
CheckFlagContact:
    push ax
    push bx
    push cx
    push dx
    mov ax, [PlayerX]
    add ax, HitboxInset
    cmp ax, 944
    jb CheckFlagContact_CheckRightEdge
    jmp CheckFlag_Done
CheckFlagContact_CheckRightEdge:
    add ax, HitboxWidth
    cmp ax, 928
    ja CheckFlagContact_CheckTopEdge
    jmp CheckFlag_Done
CheckFlagContact_CheckTopEdge:
    mov ax, [PlayerY]
    cmp ax, 144
    jb CheckFlagContact_CheckBottomEdge
    jmp CheckFlag_Done
CheckFlagContact_CheckBottomEdge:
    add ax, [PlayerHeight]
    cmp ax, 32
    ja CheckFlagContact_AwardPoints
    jmp CheckFlag_Done
CheckFlagContact_AwardPoints:
    ; Score according to row of feet. Clamp at top/bottom zone.
    mov cl, 4
    shr ax, cl
    mov bx, 5000
    cmp ax, 3
    jbe CheckFlag_Award
    mov bx, 2000
    cmp ax, 4
    je CheckFlag_Award
    mov bx, 800
    cmp ax, 5
    je CheckFlag_Award
    mov bx, 400
    cmp ax, 7
    jbe CheckFlag_Award
    mov bx, 100
CheckFlag_Award:
    push bx
    call AddScore
    mov byte [Invulnerable], 0
    mov byte [GameState], 5
    mov byte [WinStage], 0
    mov word [StateTicks], 18
    mov word [PlayerX], 928
    mov word [CameraX], MaxCamera
    mov ax, 144
    sub ax, [PlayerHeight]
    mov [WinBaseY], ax
    sub ax, [PlayerY]
    jg CheckFlag_Slide
    xor ax, ax
CheckFlag_Slide:
    add ax, 17
    xor dx, dx
    mov bx, 18
    div bx
    mov [WinSlideStep], ax
    mov byte [Grounded], 0
    call SyncFrameClock
CheckFlag_Done:
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; MODULE 11 - Enemies and Shells

; Entity records: x,y,dir,type,active,fraction,timer,kick grace,fall speed (quarter pixels).
; 1=Goomba,2=Koopa,3=still shell,4=sliding shell,5=flattened,6=mushroom.
; ResetEnemies: Restore original enemy and mushroom records.
; Inputs: InitialEnemyTable
; Outputs: EnemyTable
; Registers changed: none
ResetEnemies:
    push cx
    push si
    push di
    push es
    push ds
    pop es
    mov si, InitialEnemyTable
    mov di, EnemyTable
    mov cx, 8*12
    cld
    rep movsb
    pop es
    pop di
    pop si
    pop cx
    ret

; UpdateEnemies: Activate, move, turn, fall and resolve sliding shells.
; Inputs: EnemyTable, camera, map
; Outputs: entity states and score
; Registers changed: none
UpdateEnemies:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    cmp byte [DeadFlag], 0
    je UpdateEnemies_BeginScan
    jmp UpdateEnemies_Done
UpdateEnemies_BeginScan:
    mov si, EnemyTable
    mov di, 8
UpdateEnemies_Next:
    cmp byte [si+7], 0
    jne UpdateEnemies_CheckCamera
    jmp UpdateEnemies_Advance
UpdateEnemies_CheckCamera:
    mov ax, [si]
    add ax, 32
    cmp ax, [CameraX]
    jae UpdateEnemies_CheckMushroomCull
    jmp UpdateEnemies_Remove
UpdateEnemies_CheckMushroomCull:
    cmp byte [si+6], 6
    jne UpdateEnemies_Activation
    mov ax, [si]
    add ax, TileSize
    cmp ax, [CameraX]
    ja UpdateEnemies_Activation
    jmp UpdateEnemies_Remove
UpdateEnemies_Activation:
    mov ax, [CameraX]
    add ax, 336
    cmp [si], ax
    jbe UpdateEnemies_CheckGrace
    jmp UpdateEnemies_Advance
UpdateEnemies_CheckGrace:
    cmp byte [si+10], 0
    je UpdateEnemies_Type
    dec byte [si+10]
UpdateEnemies_Type:
    cmp byte [si+6], 5
    jne UpdateEnemies_Gravity
    dec byte [si+9]
    jz UpdateEnemies_FlattenedExpired
    jmp UpdateEnemies_Advance
UpdateEnemies_FlattenedExpired:
    jmp UpdateEnemies_Remove
UpdateEnemies_Gravity:
    push si
    call EnemyFall
    cmp word [si+2], WorldHeight
    jb UpdateEnemies_CheckStillShell
    jmp UpdateEnemies_Remove
UpdateEnemies_CheckStillShell:
    cmp byte [si+6], 3
    jne UpdateEnemies_SelectSpeed
    jmp UpdateEnemies_Advance
UpdateEnemies_SelectSpeed:
    ; Horizontal speeds: Goomba 0.5, Koopa 0.75, shell 3, mushroom 1 px/tick.
    mov ax, 128
    cmp byte [si+6], 1
    je UpdateEnemies_Speed
    mov ax, 192
    cmp byte [si+6], 2
    je UpdateEnemies_Speed
    mov ax, 768
    cmp byte [si+6], 4
    je UpdateEnemies_Speed
    mov ax, 256
UpdateEnemies_Speed:
    xor bx, bx
    mov bl, [si+8]
    add ax, bx
    mov [si+8], al
    xor al, al
    mov cl, 8
    shr ax, cl
    mov cx, ax
    jcxz UpdateEnemies_Advance
UpdateEnemies_Step:
    mov bx, [si]
    add bx, [si+4]
    cmp bx, MaxPlayerX
    ja UpdateEnemies_Turn
    mov dx, [si+2]
    push dx
    push bx
    call EntityCanOccupy
    or al, al
    jz UpdateEnemies_Turn
    cmp byte [si+6], 2
    jne UpdateEnemies_CheckOthers
    ; Koopa turns at a ledge, unlike Goomba.
    mov ax, bx
    cmp word [si+4], 0
    jl UpdateEnemies_Edge
    add ax, 15
UpdateEnemies_Edge:
    add dx, 16
    push dx
    push ax
    call IsSolidTile
    or al, al
    jz UpdateEnemies_Turn
UpdateEnemies_CheckOthers:
    cmp byte [si+6], 4
    je UpdateEnemies_Commit
    cmp byte [si+6], 6
    je UpdateEnemies_Commit
    push si
    push dx
    push bx
    call EnemyBlockedByEnemy
    or al, al
    jnz UpdateEnemies_Turn
UpdateEnemies_Commit:
    mov [si], bx
    cmp byte [si+6], 4
    jne UpdateEnemies_ContinueStep
    push si
    call ShellHitsEnemies
UpdateEnemies_ContinueStep:
    loop UpdateEnemies_Step
    jmp UpdateEnemies_Advance
UpdateEnemies_Turn:
    not word [si+4]
    inc word [si+4]
    jmp UpdateEnemies_Advance
UpdateEnemies_Remove:
    mov byte [si+7], 0
UpdateEnemies_Advance:
    add si, 12
    dec di
    jz UpdateEnemies_EndScan
    jmp UpdateEnemies_Next
UpdateEnemies_EndScan:
    call ResolveShellCollisions
UpdateEnemies_Done:
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; EnemyFall: Apply falling motion to one entity.
; Inputs: stack record pointer
; Outputs: entity Y and falling speed
; Registers changed: none
EnemyFall:
    push bp
    mov bp, sp
    push si
    mov si, [bp+4]
    push ax
    push bx
    push cx
    push dx
    add byte [si+11], 2
    cmp byte [si+11], 16
    jbe EnemyFall_Speed
    mov byte [si+11], 16
EnemyFall_Speed:
    xor cx, cx
    mov cl, [si+11]
    shr cx, 1
    shr cx, 1
    ; Probe ground even if speed is below one pixel.
EnemyFall_Step:
    mov bx, [si]
    mov dx, [si+2]
    inc dx
    push dx
    push bx
    call EntityCanOccupy
    or al, al
    jz EnemyFall_Land
    jcxz EnemyFall_Done
    mov [si+2], dx
    loop EnemyFall_Step
    jmp EnemyFall_Done
EnemyFall_Land:
    mov byte [si+11], 0
EnemyFall_Done:
    pop dx
    pop cx
    pop bx
    pop ax
    pop si
    pop bp
    ret 2

; EnemyBlockedByEnemy: Check candidate walking entity against other walkers.
; Inputs: stack X,Y, record pointer
; Outputs: AX=1 overlap / 0 clear
; Registers changed: AX
EnemyBlockedByEnemy:
    push bp
    mov bp, sp
    push bx
    push dx
    push si
    mov bx, [bp+4]
    mov dx, [bp+6]
    mov si, [bp+8]
    push cx
    push di
    mov di, EnemyTable
    mov cx, 6
EnemyBlockedByEnemy_Loop:
    cmp di, si
    je EnemyBlockedByEnemy_Next
    cmp byte [di+7], 0
    je EnemyBlockedByEnemy_Next
    cmp byte [di+6], 2
    ja EnemyBlockedByEnemy_Next
    push di
    push dx
    push bx
    call EntityOverlap
    or al, al
    jnz EnemyBlockedByEnemy_Done
EnemyBlockedByEnemy_Next:
    add di, 12
    loop EnemyBlockedByEnemy_Loop
    xor al, al
EnemyBlockedByEnemy_Done:
    pop di
    pop cx
    xor ah, ah
    pop si
    pop dx
    pop bx
    pop bp
    ret 6
; ShellHitsEnemies: Remove walking enemies touched by one sliding shell.
; Inputs: stack shell record pointer
; Outputs: enemy states and score
; Registers changed: none
ShellHitsEnemies:
    push bp
    mov bp, sp
    push si
    mov si, [bp+4]
    push ax
    push bx
    push cx
    push dx
    push di
    mov bx, [si]
    mov dx, [si+2]
    mov di, EnemyTable
    mov cx, 6
ShellHitsEnemies_Loop:
    cmp byte [di+7], 0
    je ShellHitsEnemies_Next
    cmp byte [di+6], 2
    ja ShellHitsEnemies_Next
    push di
    push dx
    push bx
    call EntityOverlap
    or al, al
    jz ShellHitsEnemies_Next
    mov byte [di+7], 0
    push word [StackValue500]
    call AddScore
ShellHitsEnemies_Next:
    add di, 12
    loop ShellHitsEnemies_Loop
    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    pop si
    pop bp
    ret 2

; ResolveShellCollisions: Catch overlaps after gravity, wall turns and later enemy movement.
; Inputs: EnemyTable state. Output: defeated enemies and score. Registers: none.
ResolveShellCollisions:
    push ax
    push cx
    push si
    mov si, EnemyTable
    mov cx, EnemyCount
ResolveShellCollisions_Loop:
    cmp byte [si+7], 0
    je ResolveShellCollisions_Next
    cmp byte [si+6], 4
    jne ResolveShellCollisions_Next
    mov ax, [CameraX]
    add ax, ScreenWidth+TileSize
    cmp [si], ax
    ja ResolveShellCollisions_Next
    push si
    call ShellHitsEnemies
ResolveShellCollisions_Next:
    add si, EnemyRecordSize
    loop ResolveShellCollisions_Loop
    pop si
    pop cx
    pop ax
    ret

; MODULE 12 - Blocks, Coins and Power-ups

; stack x,y: trigger block using center of head. A mushroom slot is spawned on top.
; HitBlock: Apply the rule for the block hit by Mario.
; Inputs: stack X,Y
; Outputs: map, score, items
; Registers changed: none
HitBlock:
    push bp
    mov bp, sp
    push ax
    push bx
    push cx
    push dx
    push si
    push word [bp+6]
    push word [bp+4]
    call GetTile
    cmp bx, 0FFFFh
    jne HitBlock_CheckType
    jmp HitBlock_Done
HitBlock_CheckType:
    cmp al, 2
    je HitBlock_Brick
    cmp al, 3
    je HitBlock_Coin
    cmp al, 4
    je HitBlock_SpawnMushroom
    jmp HitBlock_Done
HitBlock_SpawnMushroom:
    mov si, EnemyTable+6*12
    mov cx, 2
HitBlock_FindSlot:
    cmp byte [si+7], 0
    je HitBlock_Spawn
    add si, 12
    loop HitBlock_FindSlot
    jmp HitBlock_Done
HitBlock_Spawn:
    mov byte [LevelMap+bx], 5
    mov ax, [bp+4]
    and ax, 0FFF0h
    mov [si], ax
    mov ax, [bp+6]
    and ax, 0FFF0h
    sub ax, 16
    mov [si+2], ax
    mov word [si+4], 1
    mov byte [si+6], 6
    mov byte [si+7], 1
    mov word [si+8], 0
    mov word [si+10], 0
    jmp HitBlock_Done
HitBlock_Brick:
    cmp byte [Health], 2
    jne HitBlock_Done
    mov byte [LevelMap+bx], 0
    push word [StackValue50]
    call AddScore
    jmp HitBlock_Done
HitBlock_Coin:
    mov byte [LevelMap+bx], 5
    mov ax, [bp+4]
    and ax, 0FFF0h
    mov [CoinPopX], ax
    mov ax, [bp+6]
    and ax, 0FFF0h
    sub ax, 16
    mov [CoinPopY], ax
    mov byte [CoinPopTimer], 9
    call AwardCoin
HitBlock_Done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret 4

; Collect coins at the player's occupied tile coordinates (all corners and middle row).
; CollectMapCoins: Check each tile touched by Mario for coins.
; Inputs: hero state
; Outputs: map and score
; Registers changed: none
CollectMapCoins:
    push ax
    push bx
    push cx
    push dx
    push si
    cmp byte [DeadFlag], 0
    jne CollectMapCoins_Done
    mov dx, [PlayerY]
    mov cx, [PlayerHeight]
CollectMapCoins_Row:
    mov si, [PlayerX]
    add si, HitboxInset
    push dx
    push si
    call CollectCoinPoint
    add si, HitboxWidth-1
    push dx
    push si
    call CollectCoinPoint
    cmp cx, 1
    je CollectMapCoins_Done
    cmp cx, 16
    jbe CollectMapCoins_Last
    add dx, 16
    sub cx, 16
    jmp CollectMapCoins_Row
CollectMapCoins_Last:
    add dx, cx
    dec dx
    mov cx, 1
    jmp CollectMapCoins_Row
CollectMapCoins_Done:
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret
; CollectCoinPoint: Collect a coin at a world pixel.
; Inputs: stack X,Y
; Outputs: map, coins, score
; Registers changed: none
CollectCoinPoint:
    push bp
    mov bp, sp
    push ax
    push bx
    push word [bp+6]
    push word [bp+4]
    call GetTile
    cmp al, 11
    jne CollectCoinPoint_Done
    mov byte [LevelMap+bx], 0
    call AwardCoin
CollectCoinPoint_Done:
    pop bx
    pop ax
    pop bp
    ret 4

; UpdateCoinPop: Animate a released question-block coin.
; Inputs: coin animation state
; Outputs: coin timer and Y
; Registers changed: none
UpdateCoinPop:
    cmp byte [CoinPopTimer], 0
    je UpdateCoinPop_Done
    dec byte [CoinPopTimer]
    sub word [CoinPopY], 2
UpdateCoinPop_Done:
    ret

; FindGrowthSpace: Find an adjacent same-feet clear position after collecting a mushroom.
; Inputs: hero state. Output: AX=1 moved to safe location, AX=0 none found.
; Other registers preserved. Candidate displacement at most 16 pixels.
FindGrowthSpace:
    push bx
    push cx
    push dx
    push si
    push di
    mov cx, 1
    mov si, 1                  ; left path still clear
    mov di, 1                  ; right path still clear
FindGrowthSpace_Distance:
    cmp si, 0
    je FindGrowthSpace_Right
    mov bx, [PlayerX]
    sub bx, cx
    jc FindGrowthSpace_CloseLeft
    cmp bx, [CameraX]
    jb FindGrowthSpace_CloseLeft
    push bx
    call CheckGrowthCandidate
    or ax, ax
    jz FindGrowthSpace_CloseLeft
    cmp ax, 2
    je FindGrowthSpace_Found
    jmp FindGrowthSpace_Right
FindGrowthSpace_CloseLeft:
    xor si, si
FindGrowthSpace_Right:
    cmp di, 0
    je FindGrowthSpace_Next
    mov bx, [PlayerX]
    add bx, cx
    cmp bx, MaxPlayerX
    ja FindGrowthSpace_CloseRight
    push bx
    call CheckGrowthCandidate
    or ax, ax
    jz FindGrowthSpace_CloseRight
    cmp ax, 2
    je FindGrowthSpace_Found
    jmp FindGrowthSpace_Next
FindGrowthSpace_CloseRight:
    xor di, di
FindGrowthSpace_Next:
    inc cx
    cmp cx, PlayerWidth
    jbe FindGrowthSpace_Distance
    xor ax, ax
    jmp FindGrowthSpace_Done
FindGrowthSpace_Found:
    mov [PlayerX], bx
    mov byte [PlayerXFrac], 0
    mov ax, 1
FindGrowthSpace_Done:
    mov byte [PendingGrowth], 0
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    ret

; CheckGrowthCandidate: Check the lower hitbox first, then full Super Mario clearance.
; Inputs: stack candidate X. Output: AX=0 blocked, 1 reachable, 2 full clearance.
; Other registers preserved. PendingGrowth is cleared on return.
CheckGrowthCandidate:
    push bp
    mov bp, sp
    mov byte [PendingGrowth], 1
    push word [PlayerY]
    push word [bp+4]
    call CanOccupy
    mov byte [PendingGrowth], 0
    or ax, ax
    jz CheckGrowthCandidate_Done
    push word [PlayerY]
    push word [bp+4]
    call CanOccupy
    inc ax
CheckGrowthCandidate_Done:
    pop bp
    ret 2

; TryPendingGrowth: Restore full collision height as soon as space becomes available.
; Inputs: hero state. Outputs: clears temporary collision recovery if possible.
; Registers changed: None.
TryPendingGrowth:
    push ax
    cmp byte [PendingGrowth], 0
    je TryPendingGrowth_Done
    mov byte [PendingGrowth], 0
    push word [PlayerY]
    push word [PlayerX]
    call CanOccupy
    or al, al
    jnz TryPendingGrowth_Done
    mov byte [PendingGrowth], 1
TryPendingGrowth_Done:
    pop ax
    ret

; MODULE 13 - Score, Health, Lives and HUD

; PrintMenuText: Render NUL-terminated ASCII using the embedded 5x7 bitmap font.
; Stack inputs: text pointer, packed row/column, colour. Returns: none.
; Registers changed: None. Text outside 40x25 character cells is clipped.
PrintMenuText:
    push bp
    mov bp, sp
    sub sp, 2                 ; local current text column
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov dx, [bp+6]
    cmp dh, 25
    jae PrintMenuText_Done
    cmp dl, 40
    jae PrintMenuText_Done
    xor ax, ax
    mov al, dl
    mov [bp-2], ax
    mov al, dh
    mov bx, 2560             ; 8 pixel rows * 320 bytes
    mul bx
    mov di, ax
    mov ax, [bp-2]
    shl ax, 1
    shl ax, 1
    shl ax, 1
    add di, ax
    mov es, [BufferSegment]
    mov si, [bp+4]
PrintMenuText_Character:
    cmp word [bp-2], 40
    jae PrintMenuText_Done
    xor ax, ax
    lodsb
    or al, al
    jz PrintMenuText_Done
    cmp al, 127
    jbe PrintMenuText_Ascii
    mov al, '?'
PrintMenuText_Ascii:
    shl ax, 1
    shl ax, 1
    shl ax, 1
    mov bx, FontData
    add bx, ax
    push di
    mov dh, 8
PrintMenuText_Row:
    mov dl, [bx]
    inc bx
    mov cx, 8
PrintMenuText_Pixel:
    shl dl, 1
    jnc PrintMenuText_SkipPixel
    mov al, [bp+8]
    mov [es:di], al
PrintMenuText_SkipPixel:
    inc di
    loop PrintMenuText_Pixel
    add di, ScreenWidth-8
    dec dh
    jnz PrintMenuText_Row
    pop di
    add di, 8
    inc word [bp-2]
    jmp PrintMenuText_Character
PrintMenuText_Done:
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    mov sp, bp
    pop bp
    ret 6

; DrawTextTable: Draw a list of text fields using the existing bitmap font.
; Inputs: stack table address. Each record is 3 words: text, row/column, colour.
; A zero text pointer ends the list. Outputs: buffer pixels. Registers: none.
DrawTextTable:
    push bp
    mov bp, sp
    push si
    mov si, [bp+4]
DrawTextTable_Next:
    cmp word [si], 0
    je DrawTextTable_Done
    push word [si+4]
    push word [si+2]
    push word [si]
    call PrintMenuText
    add si, 6
    jmp DrawTextTable_Next
DrawTextTable_Done:
    pop si
    pop bp
    ret 2

; AddScore: Add points and clamp score to 999999.
; Inputs: stack points
; Outputs: ScoreLow, ScoreHigh
; Registers changed: none
AddScore:
    push bp
    mov bp, sp
    push ax
    mov ax, [bp+4]
    add [ScoreLow], ax
    adc word [ScoreHigh], 0
    cmp word [ScoreHigh], 15
    ja AddScore_Clamp
    jb AddScore_Done
    cmp word [ScoreLow], 16959
    jbe AddScore_Done
AddScore_Clamp:
    mov word [ScoreHigh], 15
    mov word [ScoreLow], 16959
AddScore_Done:
    pop ax
    pop bp
    ret 2
; AwardLife: Increase life count, capped at 99.
; Inputs: Lives
; Outputs: Lives
; Registers changed: none
AwardLife:
    cmp byte [Lives], MaxLives
    jae AwardLife_Done
    inc byte [Lives]
AwardLife_Done:
    ret
; AwardCoin: Add coin points and grant a life at 100 coins.
; Inputs: coin and score state
; Outputs: coins, score, lives
; Registers changed: none
AwardCoin:
    push word [StackValue200]
    call AddScore
    inc byte [Coins]
    cmp byte [Coins], MaxCoins
    jb AwardCoin_Done
    mov byte [Coins], 0
    call AwardLife
AwardCoin_Done:
    ret
; AwardStomp: Award chained stomp score or extra life.
; Inputs: StompChain
; Outputs: score or lives, chain
; Registers changed: none
AwardStomp:
    push ax
    push bx
    xor bx, bx
    mov bl, [StompChain]
    cmp bl, 10
    jae AwardStomp_Life
    shl bx, 1
    push word [StompPoints+bx]
    call AddScore
    inc byte [StompChain]
    jmp AwardStomp_Done
AwardStomp_Life:
    call AwardLife
AwardStomp_Done:
    pop bx
    pop ax
    ret

; DrawHUD: Rebuild all 16 HUD rows in the off-screen buffer every frame.
; Inputs: game score, lives, coins, clock and HP. Output: buffered HUD.
; Registers changed: None.

DrawHUD:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov es, [BufferSegment]
    xor di, di
    xor ax, ax
    mov cx, ScreenWidth*HUDHeight/2
    cld
    rep stosw
    mov ax, [ScoreLow]
    mov dx, [ScoreHigh]
    mov di, PracticeScore+5
    mov cx, 6
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    xor ax, ax
    mov al, [Coins]
    xor dx, dx
    mov di, PracticeCoins+1
    mov cx, 2
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    xor ax, ax
    mov al, [Lives]
    xor dx, dx
    mov di, PracticeLives+1
    mov cx, 2
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov ax, [TimeLeft]
    xor dx, dx
    mov di, HUDTimeText+2
    mov cx, 3
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov si, HUDTextTable
    push si
    call DrawTextTable
    call DrawHUDHearts
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; DrawHUDHearts: Draw both 8x8 hearts in the off-screen buffer.
; Inputs: Health game state. Outputs: heart icons. Registers changed: None.

DrawHUDHearts:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es
    mov es, [BufferSegment]
    mov di, 2848          ; (288,8)
    mov si, HeartOutline
    cmp byte [Health], 1
    jb HUDHeart_First
    mov si, HeartFilled
HUDHeart_First:
    push di
    push si
    call DrawHeart8
    mov di, 2856          ; (296,8)
    mov si, HeartOutline
    cmp byte [Health], 2
    jb HUDHeart_Second
    mov si, HeartFilled
HUDHeart_Second:
    push di
    push si
    call DrawHeart8
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; DrawHeart8: Draw an 8x8 heart bitmap in the HUD.
; Inputs: stack source bitmap, destination offset
; Outputs: buffer pixels
; Registers changed: none
DrawHeart8:
    push bp
    mov bp, sp
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    mov si, [bp+4]
    mov di, [bp+6]
    push es
    mov es, [BufferSegment]
    mov dx, 8
Heart_Row:
    lodsb
    mov bl, al
    mov cx, 8
Heart_Pixel:
    xor al, al
    shl bl, 1
    jnc Heart_Write
    mov al, ColourHeart
Heart_Write:
    stosb
    loop Heart_Pixel
    add di, 312
    dec dx
    jnz Heart_Row
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    pop bp
    ret 4

; Divide the 32-bit number by 10, push each remainder, then pop in order.
; FormatDecimal: Convert unsigned double-word binary value to fixed-width decimal.
; Inputs: stack low, high, last digit pointer, digit count
; Outputs: digit string
; Registers changed: none
FormatDecimal:
    push bp
    mov bp, sp
    push ax
    push dx
    push di
    push cx
    mov ax, [bp+4]
    mov dx, [bp+6]
    mov di, [bp+8]
    mov cx, [bp+10]
    push bx
    push si
    mov bx, 10
FormatDecimal_Push:
    push ax
    mov ax, dx
    xor dx, dx
    div bx
    mov si, ax
    pop ax
    div bx
    push dx
    mov dx, si
    loop FormatDecimal_Push
    mov cx, [bp+10]
    sub di, cx
    inc di
FormatDecimal_Pop:
    pop ax
    add al, '0'
    mov [di], al
    inc di
    loop FormatDecimal_Pop
    pop si
    pop bx
    pop cx
    pop di
    pop dx
    pop ax
    pop bp
    ret 8

; FormatFinalScore: Format the final 32-bit score.
; Inputs: score state
; Outputs: ResultScore string
; Registers changed: none
FormatFinalScore:
    push ax
    push dx
    push di
    push cx
    mov ax, [ScoreLow]
    mov dx, [ScoreHigh]
    mov di, ResultScore+5
    mov cx, 6
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    pop cx
    pop di
    pop dx
    pop ax
    ret

; MODULE 14 - Game States, Screens and Menus

StateDispatch:
    xor bx, bx
    mov bl, [GameState]
    shl bx, 1
    jmp word [StateTable+bx]

StateTitle:
    call ShowMenu
    cmp al, 1
    je StateStartGame
    mov byte [GameState], 8
    jmp StateDispatch
StateStartGame:
    call NewGame
    mov byte [GameState], 1
    call SyncFrameClock
    call RenderFrame
    jmp StateDispatch

StatePlaying:
    call WaitFrame
    cmp byte [KeyStateTable+ScanEsc], 0
    je StatePlaying_CheckPause
    jmp ReturnToTitle
StatePlaying_CheckPause:
    cmp byte [PausePressed], 0
    je StatePlaying_Update
    mov byte [PausePressed], 0
    mov byte [GameState], 2
    call DrawPauseOverlay
    jmp StateDispatch
StatePlaying_Update:
    mov ax, [FrameElapsed]
    mov [PendingSteps], ax
    mov word [FrameElapsed], 1
StatePlaying_Step:
    ; Debug commands apply only to the active game and require a fresh press.
    call ApplyDebugKeys
    call UpdatePlayer
    call UpdateEnemies
    call ResolveContacts
    call CollectMapCoins
    call UpdateCoinPop
    call UpdateGameClock
    cmp byte [DeadFlag], 0
    je StatePlaying_CheckFlag
    call BeginDeath
    jmp StateDispatch
StatePlaying_CheckFlag:
    call CheckFlagContact
    cmp byte [GameState], 5
    jne StatePlaying_Camera
    jmp StateDispatch
StatePlaying_Camera:
    call UpdateCamera
    dec word [PendingSteps]
    jnz StatePlaying_Step
    call RenderFrame
    jmp StateDispatch

StatePaused:
    call WaitFrame
    cmp byte [KeyStateTable+ScanEsc], 0
    jne ReturnToTitle
StatePaused_CheckP:
    cmp byte [PausePressed], 0
    je StatePaused_Done
    mov byte [PausePressed], 0
    mov byte [GameState], 1
    call RenderFrame
    call SyncFrameClock
StatePaused_Done:
    jmp StateDispatch

StateComplete:
    call WaitFrame
    cmp byte [EnterPressed], 0
    jne ReturnToTitle
StateComplete_Wait:
    jmp StateDispatch

StateGameOver:
    call WaitFrame
    cmp byte [EnterPressed], 0
    jne ReturnToTitle
StateGameOver_Wait:
    jmp StateDispatch

ReturnToTitle:
    ; Keep the handler installed and wait for the transition key release.
    cmp byte [KeyStateTable+ScanEsc], 0
    jne ReturnToTitle_Wait
    cmp byte [KeyStateTable+ScanEnter], 0
    je ReturnToTitle_Released
ReturnToTitle_Wait:
    call WaitFrame
    jmp ReturnToTitle
ReturnToTitle_Released:
    mov byte [MenuAction], 0
    mov byte [GameState], 0
    jmp StateDispatch

; START / EXIT MENU
; Up / Down choose, Enter confirms. Esc exits.
; ShowMenu: Draw the title and process fresh menu key presses using IRQ1.
; Inputs: None. Output: AX=1 start or AX=0 exit. Other registers preserved.
ShowMenu:
    mov byte [MenuSelection], 0
    mov byte [MenuAction], 0
ShowMenu_Redraw:
    call DrawMenuScreen
ShowMenu_Wait:
    call ReadMenuAction
    cmp al, ScanC
    je ShowMenu_Colours
    cmp al, ScanUp
    je ShowMenu_Start
    cmp al, ScanDown
    je ShowMenu_ExitSelect
    cmp al, ScanEnter
    je ShowMenu_Confirm
    cmp al, ScanEsc
    je ShowMenu_Cancel
    jmp ShowMenu_Wait
ShowMenu_Colours:
    call ShowColourTest
    jmp ShowMenu_Redraw
ShowMenu_Start:
    mov byte [MenuSelection], 0
    jmp ShowMenu_Redraw
ShowMenu_ExitSelect:
    mov byte [MenuSelection], 1
    jmp ShowMenu_Redraw
ShowMenu_Confirm:
    cmp byte [MenuSelection], 0
    jne ShowMenu_Cancel
    mov ax, 1
    ret
ShowMenu_Cancel:
    xor ax, ax
    ret

; ReadMenuAction: Wait for a new keyboard make event; timer controls the poll.
; Inputs: None. Output: AX=scan code. Other registers preserved.
ReadMenuAction:
ReadMenuAction_Wait:
    cli
    xor ax, ax
    mov al, [MenuAction]
    mov byte [MenuAction], 0
    sti
    or al, al
    jnz ReadMenuAction_Done
    call WaitFrame
    jmp ReadMenuAction_Wait
ReadMenuAction_Done:
    ret

; DrawMenuScreen: Render title graphics and text into the off-screen buffer.
; Inputs: MenuSelection (game state). Output: one displayed frame.
; Registers changed: None.

DrawMenuScreen:
    push ax
    push bx
    push cx
    push dx
    push si

    call ClearBuffer
    xor bx, bx
    mov cx, 20
DrawMenu_Ground:
    push word [StackValue1]
    push word [StackValue160]
    push bx
    call DrawTile
    push word [StackValue1]
    push word [StackValue176]
    push bx
    call DrawTile
    add bx, 16
    loop DrawMenu_Ground

    push word [StackValue0]
    push word [StackAddressMarioModel]
    push word [StackValue16]
    push word [StackValue144]
    push word [StackValue55]
    call DrawModel

    push word [StackValue0]
    push word [StackAddressKoopaModel]
    push word [StackValue16]
    push word [StackValue144]
    push word [StackValue247]
    call DrawModel

    ; A dark title banner with a gold border.
    push word [StackValue26]
    push word [StackValue27]
    push word [StackValue224]
    push word [StackValue22]
    push word [StackValue48]
    call FillRect
    push word [StackValue2]
    push word [StackValue23]
    push word [StackValue220]
    push word [StackValue24]
    push word [StackValue50]
    call FillRect

    mov si, MenuHeadingTable
    push si
    call DrawTextTable
    cmp byte [MenuSelection], 0
    je DrawMenu_StartSelected
    mov si, MenuExitChoiceTable
    push si
    call DrawTextTable
    jmp DrawMenu_Instructions

DrawMenu_StartSelected:
    mov si, MenuStartChoiceTable
    push si
    call DrawTextTable
DrawMenu_Instructions:
    mov si, MenuFooterTable
    push si
    call DrawTextTable
    call PresentBuffer
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; ApplyDebugKeys: Optional documented viva test shortcuts, used only while playing.
; Inputs: key event latches. Outputs: timer or coin count set. Registers: none.
ApplyDebugKeys:
    cmp byte [DebugTimePressed], 0
    je ApplyDebugKeys_Coins
    mov byte [DebugTimePressed], 0
    mov word [TimeLeft], 5
    mov word [ClockPhaseLow], 0
    mov word [ClockPhaseHigh], 0
ApplyDebugKeys_Coins:
    cmp byte [DebugCoinsPressed], 0
    je ApplyDebugKeys_Done
    mov byte [DebugCoinsPressed], 0
    mov byte [Coins], 99
ApplyDebugKeys_Done:
    ret

; DrawPauseOverlay: Draw the pause panel over the existing frame.
; Inputs: buffer
; Outputs: paused VGA frame
; Registers changed: none
DrawPauseOverlay:
    push si
    mov si, PausePanelGeometry
    push si
    call DrawPanelFromGeometry
    mov si, PauseTextTable
    push si
    call DrawTextTable
    call PresentBuffer
    pop si
    ret

; DrawResultPanel: Clear buffer and draw result screen border.
; Inputs: buffer. Outputs: buffer panel. Registers changed: none.
DrawResultPanel:
    push si
    call ClearBuffer
    mov si, ResultPanelGeometry
    push si
    call DrawPanelFromGeometry
    pop si
    ret

; DrawPanelFromGeometry: Pass a geometry record to the bordered rectangle procedure.
; Inputs: stack geometry pointer. Outputs: buffer panel. Registers: none.
DrawPanelFromGeometry:
    push bp
    mov bp, sp
    push ax
    push cx
    push dx
    push si
    push di
    push es
    mov si, [bp+4]           ; offset, width, height
    mov es, [BufferSegment]
    mov di, [si]
    mov dx, [si+4]
    cld
DrawPanel_Row:
    mov cx, [si+2]
    mov al, ColourBlack
    cmp dx, [si+4]
    je DrawPanel_Border
    cmp dx, 1
    je DrawPanel_Border
    mov byte [es:di], ColourWhite
    inc di
    sub cx, 2
    rep stosb
    mov byte [es:di], ColourWhite
    inc di
    jmp DrawPanel_Next
DrawPanel_Border:
    mov al, ColourWhite
    rep stosb
DrawPanel_Next:
    add di, ScreenWidth
    sub di, [si+2]
    dec dx
    jnz DrawPanel_Row
    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop ax
    pop bp
    ret 2

; DrawLifeLostScreen: Draw world, hero and lives remaining.
; Inputs: Lives
; Outputs: life-lost VGA frame
; Registers changed: none
DrawLifeLostScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    call DrawResultPanel
    push word [StackValue0]
    push word [StackAddressMarioModel]
    push word [StackValue16]
    push word [StackValue94]
    push word [StackValue132]
    call DrawModel
    xor ax, ax
    mov al, [Lives]
    xor dx, dx
    mov di, ResultLives+1
    mov cx, 2
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov si, LifeLostTextTable
    push si
    call DrawTextTable
    call PresentBuffer
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; DrawGameOverScreen: Draw final score, coins, time and return instruction.
; Inputs: score, coins, time
; Outputs: game-over VGA frame
; Registers changed: none
DrawGameOverScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    call DrawResultPanel
    call FormatFinalScore
    xor ax, ax
    mov al, [Coins]
    xor dx, dx
    mov di, ResultCoins+1
    mov cx, 2
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov ax, [TimeLeft]
    xor dx, dx
    mov di, ResultTime+2
    mov cx, 3
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov si, GameOverTextTable
    push si
    call DrawTextTable
    call PresentBuffer
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; DrawCompleteScreen: Draw pre-bonus score, coins, time bonus and final score.
; Inputs: score and time state
; Outputs: level-complete VGA frame
; Registers changed: none
DrawCompleteScreen:
    push ax
    push bx
    push cx
    push dx
    push si
    push di
    call DrawResultPanel
    mov ax, [PreBonusLow]
    mov dx, [PreBonusHigh]
    mov di, ResultBase+5
    mov cx, 6
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    xor ax, ax
    mov al, [Coins]
    xor dx, dx
    mov di, ResultCoins+1
    mov cx, 2
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov ax, [TimeLeft]
    xor dx, dx
    mov di, ResultTime+2
    mov cx, 3
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    mov ax, [TimeBonus]
    xor dx, dx
    mov di, ResultBonus+4
    mov cx, 5
    push cx
    push di
    push dx
    push ax
    call FormatDecimal
    call FormatFinalScore
    mov si, CompleteTextTable
    push si
    call DrawTextTable
    call PresentBuffer
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

; MODULE 15 - Win, Lose, Restart and Clean Exit

StateDying:
    call WaitFrame
    mov cx, [FrameElapsed]
    cmp cx, [StateTicks]
    jbe StateDying_Animate
    mov cx, [StateTicks]
StateDying_Animate:
    call AnimateDeath
    loop StateDying_Animate
    call RenderFrame
    call CountStateTicks
    cmp word [StateTicks], 0
    jne StateDying_Done
    cmp byte [Lives], 0
    je StateDying_NoLife
    dec byte [Lives]
StateDying_NoLife:
    cmp byte [Lives], 0
    je StateDying_GameOver
    mov byte [GameState], 4
    call DrawLifeLostScreen
    mov word [StateTicks], 37
    call SyncFrameClock
    jmp StateDispatch
StateDying_GameOver:
    mov byte [GameState], 7
    mov byte [EnterPressed], 0
    call DrawGameOverScreen
StateDying_Done:
    jmp StateDispatch

StateLifeLost:
    call WaitFrame
    call CountStateTicks
    cmp word [StateTicks], 0
    jne StateLifeLost_Done
    call ResetLevel
    mov byte [GameState], 1
    call RenderFrame
    call SyncFrameClock
StateLifeLost_Done:
    jmp StateDispatch

StateWin:
    call WaitFrame
    cmp byte [WinStage], 0
    jne StateWin_Count
    ; Slide down the pole to the top of the base block.
    mov ax, [FrameElapsed]
    cmp ax, [StateTicks]
    jbe StateWin_StepCount
    mov ax, [StateTicks]
StateWin_StepCount:
    mul word [WinSlideStep]
    add ax, [PlayerY]
    cmp ax, [WinBaseY]
    jle StateWin_SetY
    mov ax, [WinBaseY]
StateWin_SetY:
    mov [PlayerY], ax
    call RenderFrame
StateWin_Count:
    call CountStateTicks
    cmp word [StateTicks], 0
    je StateWin_StageFinished
    jmp StateDispatch
StateWin_StageFinished:
    cmp byte [WinStage], 0
    jne StateWin_Finish
    mov byte [WinStage], 1
    mov byte [HidePlayer], 1
    mov word [StateTicks], 18
    call RenderFrame
    call SyncFrameClock
    jmp StateDispatch
StateWin_Finish:
    mov ax, [ScoreLow]
    mov [PreBonusLow], ax
    mov ax, [ScoreHigh]
    mov [PreBonusHigh], ax
    mov ax, [TimeLeft]
    mov bx, 50
    mul bx
    mov [TimeBonus], ax
    push ax
    call AddScore
    mov byte [GameState], 6
    mov byte [EnterPressed], 0
    call DrawCompleteScreen
StateWin_Done:
    jmp StateDispatch

StateExit:
    ; Let the title trigger key finish before handing IRQ1 back to BIOS.
    cmp byte [KeyStateTable+ScanEsc], 0
    jne StateExit_WaitRelease
    cmp byte [KeyStateTable+ScanEnter], 0
    je StateExit_Restore
StateExit_WaitRelease:
    call WaitFrame
    jmp StateExit
StateExit_Restore:
    call ReleaseGameKeyboard
    call RestoreTimer
    call RestoreTextMode
    mov es, [BufferSegment]
    mov ah, 49h
    int 21h
    mov ax, 4C00h
    int 21h

; NewGame: Start from initial score, coins, lives and restored level.
; Inputs: none. Outputs: initial game state. Registers changed: None.
NewGame:
    mov word [ScoreLow], 0
    mov word [ScoreHigh], 0
    mov byte [Coins], 0
    mov byte [Lives], StartingLives
    call ResetLevel
    ret

; ResetLevel: Restore level, timer and life-local state.
; Inputs: none
; Outputs: level reset; score/coins/lives retained
; Registers changed: none
ResetLevel:
    mov word [TimeLeft], StartingTime
    mov word [ClockPhaseLow], 0
    mov word [ClockPhaseHigh], 0
    mov byte [HidePlayer], 0
    mov byte [PausePressed], 0
    mov byte [EnterPressed], 0
    mov byte [DebugTimePressed], 0
    mov byte [DebugCoinsPressed], 0
    call ResetPlayer
    ret

; ResetPlayer: Restore hero, camera, map and enemies for a new life.
; Inputs: none
; Outputs: initial hero and level state
; Registers changed: none
ResetPlayer:
    mov word [PlayerX], 32
    mov byte [PlayerXFrac], 0
    mov byte [FacingLeft], 0
    mov word [VelocityX], 0
    mov word [PlayerY], 144
    mov word [PlayerYFP], 36864
    mov word [VelocityY], 0
    mov word [CameraX], 0
    mov word [PlayerHeight], 16
    mov byte [Health], 1
    mov byte [DeadFlag], 0
    mov byte [PendingGrowth], 0
    mov byte [Invulnerable], 0
    mov byte [StompChain], 0
    mov byte [CoinPopTimer], 0
    mov byte [Grounded], 1
    mov byte [JumpLatch], 1
    call ResetMap
    call ResetEnemies
    ret

; BeginDeath: Enter dying state, reset animation timing and choose death velocity.
; Inputs: hero and game state. Output: dying state. Registers changed: None.

BeginDeath:
    mov byte [Grounded], 0        ; always use airborne pose during death
    mov byte [GameState], 3
    mov byte [Invulnerable], 0
    mov word [StateTicks], 27       ; approximately 1.5 seconds
    mov word [DeathVelocity], -9
    cmp word [PlayerY], WorldHeight
    jl BeginDeath_Done
    mov word [DeathVelocity], 3     ; pit death: no upward hop
BeginDeath_Done:
    call SyncFrameClock
    ret

; AnimateDeath: Advance the death animation one timer tick.
; Inputs: death state
; Outputs: PlayerY, DeathVelocity
; Registers changed: none
AnimateDeath:
    push ax
    ; About 45 pixels upward, then accelerated falling with no collisions.
    mov ax, [DeathVelocity]
    add [PlayerY], ax
    cmp word [PlayerY], 240
    jle AnimateDeath_Gravity
    mov word [PlayerY], 240
AnimateDeath_Gravity:
    cmp word [DeathVelocity], 0
    jge AnimateDeath_Fall
    inc word [DeathVelocity]
    pop ax
    ret
AnimateDeath_Fall:
    add word [DeathVelocity], 2
    pop ax
    ret

; SHARED DATA - GROUPED BY MODULE (all in the same COM segment)

; MODULE 01 DATA - Program Skeleton and Build Setup
; Read-only words for original-8086 stack arguments (no immediate PUSH).
StackValue1 dw 1
StackValue160 dw 160
StackValue176 dw 176
StackValue0 dw 0
StackAddressMarioModel dw MarioModel
StackValue16 dw 16
StackValue144 dw 144
StackValue55 dw 55
StackAddressKoopaModel dw KoopaModel
StackValue247 dw 247
StackValue26 dw 26
StackValue27 dw 27
StackValue224 dw 224
StackValue22 dw 22
StackValue48 dw 48
StackValue2 dw 2
StackValue23 dw 23
StackValue220 dw 220
StackValue24 dw 24
StackValue50 dw 50
StackValue20 dw 20
StackValue28 dw 28
StackValue3 dw 3
StackAddressCoinModel dw CoinModel
StackValue200 dw 200
StackValue500 dw 500
StackValue400 dw 400
StackValue1000 dw 1000
StackValue94 dw 94
StackValue132 dw 132

; MODULE 02 DATA - Video Mode and Colours
; MODEL PALETTE (VGA DAC 0..63)
ModelPalette:
    db 28, 46, 61      ; 0  Sky / transparent model pixels
    db 43, 23, 2       ; 1  Goomba brown
    db 0, 0, 0         ; 2  Black
    db 63, 63, 63      ; 3  White
    db 59, 47, 36      ; 4  Skin (small Mario / Goomba)
    db 61, 0, 0        ; 5  Mario red
    db 0, 27, 48       ; 6  Mario blue
    db 36, 17, 0       ; 7  Dark brown
    db 36, 18, 2       ; 8  Brown
    db 63, 58, 11      ; 9  Yellow
    db 50, 23, 4       ; 10 Koopa dark orange
    db 63, 29, 5       ; 11 Koopa bright orange
    db 45, 1, 1        ; 12 Koopa dark red
    db 59, 3, 3        ; 13 Koopa bright red
    db 63, 45, 27      ; 14 Super Mario light peach
    db 59, 42, 23      ; 15 Super Mario shaded peach
    db 5, 31, 52       ; 16 Super Mario blue highlight
    db 29, 20, 2       ; 17 Super Mario dark brown
    db 59, 54, 10      ; 18 Super Mario yellow
    db 40, 22, 5       ; 19 Super Mario medium brown
    db 56, 4, 4        ; 20 Super Mario shaded red
    db 61, 14, 4       ; 21 Super Mario orange-red detail

    ; Environment colours
    db 16, 2, 0       ; 22 Question outline
    db 35, 10, 2       ; 23 Question shadow
    db 52, 22, 3       ; 24 Question orange shadow
    db 63, 42, 0       ; 25 Question golden face
    db 63, 49, 12       ; 26 Question gold highlight
    db 63, 56, 33       ; 27 Question cream
    db 63, 63, 57       ; 28 Question white
    db 63, 29, 3       ; 29 Question orange
    db 2, 15, 6       ; 30 Pipe dark outline
    db 4, 27, 11       ; 31 Pipe dark green
    db 8, 42, 17       ; 32 Pipe main green
    db 18, 54, 23       ; 33 Pipe light green
    db 40, 61, 35       ; 34 Pipe bright highlight
    db 14, 6, 3       ; 35 Brick dark outline
    db 21, 9, 4       ; 36 Brick deep mortar
    db 38, 13, 4       ; 37 Brick dark
    db 54, 23, 6       ; 38 Brick main orange
    db 62, 35, 11       ; 39 Brick highlight
    db 63, 45, 23       ; 40 Brick bright edge
    db 45, 18, 5       ; 41 Brick mid orange
    db 23, 12, 6       ; 42 Ground dark soil
    db 39, 21, 10       ; 43 Ground soil
    db 12, 40, 15       ; 44 Ground grass edge
    db 30, 55, 21       ; 45 Ground grass top
    db 60, 6, 6         ; 46 Red shell colour

; MODULE 03 DATA - Level Map and Tile Drawing
TileModelTable:
    dw 0, GroundTopModel, BrickBlockModel, QuestionBlockModel, QuestionBlockModel
    dw EmptyBlockModel, PipeSmallTopLeftModel, PipeSmallTopRightModel
    dw PipeSmallBodyLeftModel, PipeSmallBodyRightModel, StairBlockModel, CoinModel
    dw FlagBodyModel, PipeLargeTopLeftModel, PipeLargeTopRightModel
    dw PipeLargeMiddleLeftModel, PipeLargeMiddleRightModel
    dw PipeLargeBottomLeftModel, PipeLargeBottomRightModel

BrickBlockModel:
    db 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35
    db 35, 39, 40, 39, 39, 39, 39, 39, 36, 39, 40, 39, 39, 39, 39, 35
    db 35, 38, 38, 38, 38, 38, 38, 37, 36, 38, 38, 38, 38, 38, 37, 35
    db 35, 38, 38, 38, 41, 38, 38, 37, 36, 38, 38, 41, 38, 38, 37, 35
    db 35, 37, 37, 37, 37, 37, 37, 37, 36, 37, 37, 37, 37, 37, 37, 35
    db 35, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 35
    db 35, 39, 39, 39, 36, 39, 40, 39, 39, 39, 39, 39, 36, 39, 39, 35
    db 35, 38, 38, 37, 36, 38, 38, 38, 38, 38, 38, 37, 36, 38, 37, 35
    db 35, 38, 38, 37, 36, 38, 38, 41, 38, 38, 38, 37, 36, 38, 37, 35
    db 35, 37, 37, 37, 36, 37, 37, 37, 37, 37, 37, 37, 36, 37, 37, 35
    db 35, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 36, 35
    db 35, 39, 40, 39, 39, 39, 39, 39, 36, 39, 40, 39, 39, 39, 39, 35
    db 35, 38, 38, 38, 38, 38, 38, 37, 36, 38, 38, 38, 38, 38, 37, 35
    db 35, 38, 38, 38, 38, 38, 41, 37, 36, 38, 38, 38, 41, 38, 37, 35
    db 35, 37, 37, 37, 37, 37, 37, 37, 36, 37, 37, 37, 37, 37, 37, 35
    db 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35

QuestionBlockModel:
    db 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22
    db 22, 27, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 25, 29, 22
    db 22, 27, 22, 22, 25, 25, 25, 25, 25, 25, 25, 25, 22, 22, 24, 22
    db 22, 27, 22, 27, 25, 22, 28, 28, 28, 28, 27, 25, 22, 27, 24, 22
    db 22, 27, 25, 25, 25, 28, 27, 27, 27, 27, 27, 22, 25, 29, 24, 22
    db 22, 27, 25, 25, 25, 27, 27, 22, 22, 22, 27, 22, 25, 29, 24, 22
    db 22, 27, 25, 25, 25, 22, 22, 25, 22, 28, 27, 22, 25, 29, 24, 22
    db 22, 27, 25, 25, 25, 25, 25, 22, 28, 27, 29, 22, 25, 29, 24, 22
    db 22, 25, 25, 25, 25, 25, 25, 27, 27, 22, 22, 25, 29, 29, 24, 22
    db 22, 25, 25, 25, 25, 25, 25, 29, 29, 25, 25, 25, 29, 29, 24, 22
    db 22, 25, 25, 25, 25, 25, 25, 28, 28, 25, 25, 29, 29, 29, 24, 22
    db 22, 25, 25, 25, 25, 25, 25, 28, 27, 25, 29, 29, 29, 29, 24, 22
    db 22, 25, 22, 22, 25, 25, 29, 22, 22, 29, 29, 29, 22, 22, 24, 22
    db 22, 25, 22, 27, 24, 24, 24, 24, 24, 24, 24, 24, 22, 27, 24, 22
    db 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 22
    db 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22

GroundTopModel:
    db 45, 45, 34, 45, 45, 45, 45, 45, 34, 45, 45, 45, 45, 45, 34, 45
    db 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45
    db 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45, 45
    db 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 44
    db 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42
    db 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42

GroundBodyModel:
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42
    db 43, 43, 43, 43, 42, 42, 42, 42, 43, 43, 43, 43, 42, 42, 42, 42

; LEVEL MAP (60 columns x 12 rows)
; One byte per tile, 720 bytes in total.
; Rows 0..11, columns 0..59. Row 0 is reserved for HUD.
; Tile IDs: 0 sky, 1 ground, 2 brick, 3 coin question,
; 4 mushroom question, 5 empty block, 6..9 small pipe,
; 10 stairs, 11 coin, 12 flag, 13..18 large pipe parts.
; Characters/enemies have separate model and position data.
OriginalLevelMap:
    ; Row 00
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 40-59

    ; Row 01
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 40-59

    ; Row 02
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 12,  0    ; columns 40-59

    ; Row 03
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  3,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  2,  2,  2    ; columns 20-39
    db  4,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 12,  0    ; columns 40-59

    ; Row 04
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 11, 11,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0, 11, 11,  0,  0,  0, 11, 11,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 12,  0    ; columns 40-59

    ; Row 05
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0, 11, 11, 11,  0, 11,  0, 11, 11,  0,  0,  0,  0,  0,  0,  0, 12,  0    ; columns 40-59

    ; Row 06
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  3,  0,  0,  0    ; columns 00-19
    db  2,  4,  2,  3,  2,  2,  2,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 20-39
    db  0,  0,  0,  3,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 10,  0,  0, 12,  0    ; columns 40-59

    ; Row 07
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 13, 14,  0,  0,  0, 13    ; columns 20-39
    db 14,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 10, 10,  0,  0, 12,  0    ; columns 40-59

    ; Row 08
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  6,  7,  0,  0,  0,  0, 15, 16,  0,  0,  0, 15    ; columns 20-39
    db 16,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 10, 10, 10,  0,  0, 12,  0    ; columns 40-59

    ; Row 09
    db  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0    ; columns 00-19
    db  0,  0,  0,  0,  0,  0,  0,  0,  8,  9,  0,  0,  0,  0, 17, 18,  0,  0,  0, 17    ; columns 20-39
    db 18,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0,  0, 10, 10, 10, 10,  0,  0, 10,  0    ; columns 40-59

    ; Row 10
    db  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 00-19
    db  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 20-39
    db  1,  1,  1,  1,  0,  0,  0,  1,  1,  0,  0,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 40-59

    ; Row 11
    db  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 00-19
    db  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 20-39
    db  1,  1,  1,  1,  0,  0,  0,  1,  1,  0,  0,  1,  1,  1,  1,  1,  1,  1,  1,  1    ; columns 40-59

; 16x16 ENVIRONMENT TILE MODELS

PipeSmallTopLeftModel:
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 31, 31, 32, 32, 34, 34, 33, 32, 32, 32, 32, 32, 32, 32, 32
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32

PipeSmallTopRightModel:
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 32, 32, 32, 32, 32, 32, 32, 32, 31, 31, 31, 30, 30, 31, 31, 30
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0

PipeSmallBodyLeftModel:
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 32, 32, 34, 33, 32, 32, 32, 32, 32, 32

PipeSmallBodyRightModel:
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 31, 30, 0, 0, 0, 0

PipeLargeTopLeftModel:
    db 0, 0, 0, 0, 0, 0, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 0, 0, 0, 0, 0, 30, 30, 31, 31, 31, 31, 31, 31, 31, 31, 31
    db 0, 0, 0, 0, 30, 30, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 30, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 30, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 30, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 30, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 31, 31, 31, 32, 33, 34, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 30, 30, 30, 31, 31, 31, 32, 31, 31, 31, 31, 31
    db 0, 0, 0, 0, 0, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 34, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32

PipeLargeTopRightModel:
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 31, 31, 31, 31, 31, 31, 31, 31, 31, 30, 30, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0
    db 31, 31, 31, 31, 31, 31, 31, 30, 30, 30, 30, 30, 0, 0, 0, 0
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 30, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0

PipeLargeMiddleLeftModel:
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32

PipeLargeMiddleRightModel:
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0

PipeLargeBottomLeftModel:
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 32, 33, 33, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 31, 31, 32, 34, 34, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 30, 31, 31, 33, 33, 31, 31, 31, 31
    db 0, 0, 0, 0, 0, 0, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30

PipeLargeBottomRightModel:
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 32, 32, 32, 32, 32, 31, 31, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 31, 31, 31, 31, 31, 31, 30, 30, 30, 30, 0, 0, 0, 0, 0, 0
    db 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 0, 0, 0, 0, 0, 0

EmptyBlockModel:
    db 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22
    db 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 22
    db 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 23, 23, 22
    db 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 22
    db 22, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 23, 22
    db 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22, 22

StairBlockModel:
    db 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35
    db 35, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 40, 35
    db 35, 40, 41, 41, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 37, 35
    db 35, 40, 41, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 37, 35
    db 35, 40, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 37, 35
    db 35, 40, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 41, 37, 35
    db 35, 40, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 41, 41, 37, 35
    db 35, 40, 41, 41, 41, 41, 41, 39, 41, 41, 41, 41, 41, 41, 37, 35
    db 35, 40, 41, 41, 41, 41, 39, 41, 41, 41, 41, 41, 41, 39, 37, 35
    db 35, 40, 41, 41, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 37, 35
    db 35, 40, 41, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 37, 35
    db 35, 40, 41, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 37, 35
    db 35, 40, 39, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 41, 37, 35
    db 35, 40, 41, 41, 41, 41, 41, 41, 39, 41, 41, 41, 41, 41, 37, 35
    db 35, 40, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 37, 35
    db 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35, 35

FlagTopModel:
    db 0, 0, 0, 0, 0, 0, 30, 28, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 28, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 28, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 32, 32
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 32, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 32, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 33, 33, 32, 32, 32, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0

FlagBodyModel:
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 30, 33, 0, 0, 0, 0, 0, 0, 0, 0

LevelMap:
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; MODULE 04 DATA - Models (Sprites in the Manual)
EnemyModelTable:
    dw ShellModel, GoombaModel, KoopaModel, ShellModel
    dw ShellModel, FlatGoombaModel, MushroomModel
PlayerPoseTable: dw MarioModel,MarioWalkModel,MarioJumpModel
    dw SuperMarioModel,SuperMarioWalkModel,SuperMarioJumpModel
; SMALL MARIO MODEL (16 x 16)
MarioModel:
    db 0, 0, 0, 0, 0, 0, 5, 5, 5, 5, 5, 5, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 0
    db 0, 0, 0, 0, 0, 8, 8, 8, 4, 4, 4, 2, 4, 0, 0, 0
    db 0, 0, 0, 0, 8, 4, 8, 4, 4, 4, 4, 2, 4, 4, 4, 0
    db 0, 0, 0, 0, 8, 4, 8, 8, 4, 4, 4, 4, 2, 4, 4, 4
    db 0, 0, 0, 0, 8, 8, 4, 4, 4, 4, 4, 2, 2, 2, 2, 0
    db 0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 4, 4, 4, 4, 0, 0
    db 0, 0, 0, 0, 0, 5, 5, 6, 5, 5, 5, 5, 0, 0, 0, 0
    db 0, 0, 0, 0, 5, 5, 5, 6, 5, 5, 6, 5, 5, 5, 0, 0
    db 0, 0, 0, 5, 5, 5, 5, 6, 6, 6, 6, 5, 5, 5, 5, 0
    db 0, 0, 0, 4, 4, 5, 6, 9, 6, 6, 9, 6, 5, 4, 4, 0
    db 0, 0, 0, 4, 4, 4, 6, 6, 6, 6, 6, 6, 4, 4, 4, 0
    db 0, 0, 0, 4, 4, 6, 6, 6, 6, 6, 6, 6, 6, 4, 4, 0
    db 0, 0, 0, 0, 0, 6, 6, 6, 0, 0, 6, 6, 6, 0, 0, 0
    db 0, 0, 0, 0, 7, 7, 7, 0, 0, 0, 0, 0, 7, 7, 7, 0
    db 0, 0, 0, 7, 7, 7, 7, 0, 0, 0, 0, 0, 7, 7, 7, 7

; GOOMBA MODEL (16 x 16)
GoombaModel:
    db 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0
    db 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0
    db 0, 0, 1, 2, 2, 1, 1, 1, 1, 1, 1, 2, 2, 1, 0, 0
    db 0, 1, 1, 1, 3, 2, 1, 1, 1, 1, 2, 3, 1, 1, 1, 0
    db 0, 1, 1, 1, 3, 2, 2, 2, 2, 2, 2, 3, 1, 1, 1, 0
    db 1, 1, 1, 1, 3, 2, 3, 1, 1, 3, 2, 3, 1, 1, 1, 1
    db 1, 1, 1, 1, 3, 3, 3, 1, 1, 3, 3, 3, 1, 1, 1, 1
    db 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1
    db 0, 1, 1, 1, 1, 4, 4, 4, 4, 4, 4, 1, 1, 1, 1, 0
    db 0, 0, 0, 0, 4, 4, 4, 4, 4, 4, 4, 4, 0, 0, 0, 0
    db 0, 0, 2, 2, 4, 4, 4, 4, 4, 4, 4, 4, 2, 2, 0, 0
    db 0, 2, 2, 2, 2, 2, 4, 4, 4, 4, 2, 2, 2, 2, 2, 0
    db 0, 2, 2, 2, 2, 2, 2, 0, 0, 2, 2, 2, 2, 2, 2, 0
    db 0, 0, 2, 2, 2, 2, 2, 0, 0, 2, 2, 2, 2, 2, 0, 0

; KOOPA MODEL (16 x 16)
KoopaModel:
    db 0,0,0,0,3,3,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,2,3,3,3,0,0,0,0,0,0,0,0,0
    db 0,0,10,2,3,3,3,11,10,0,0,0,0,0,0,0
    db 0,10,11,11,3,3,11,11,11,10,0,0,0,0,0,0
    db 10,11,11,11,11,11,11,11,11,10,0,0,0,0,0,0
    db 10,11,10,11,11,11,11,10,0,0,0,0,0,0,0,0
    db 10,10,11,11,11,11,10,0,0,12,12,2,0,0,0,0
    db 0,10,10,10,11,11,2,2,12,3,3,2,12,12,0,0
    db 0,0,0,10,11,2,3,2,3,2,13,13,2,13,12,0
    db 0,0,0,0,10,2,3,2,2,2,13,13,13,2,2,12
    db 0,0,2,3,3,10,11,11,10,12,13,2,2,2,13,12
    db 0,0,0,0,2,10,10,11,10,2,3,2,12,13,13,2
    db 0,0,0,0,10,11,11,11,10,11,10,3,2,2,2,12
    db 0,0,0,0,0,10,10,10,11,11,10,2,3,3,3,2
    db 0,0,0,0,0,2,2,13,13,13,13,2,0,0,0,0
    db 0,0,0,0,2,2,2,2,2,2,2,2,0,0,0,0

; SHELL MODEL (16 x 16)
; Visible only after Mario stomps a Koopa.
ShellModel:
    db 0, 0, 0, 0, 0, 2, 2, 2, 2, 2, 2, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 2, 2, 46, 46, 46, 46, 2, 2, 0, 0, 0, 0
    db 0, 0, 0, 2, 46, 46, 2, 2, 2, 2, 46, 46, 2, 0, 0, 0
    db 0, 0, 2, 46, 46, 2, 46, 46, 46, 46, 2, 46, 46, 2, 0, 0
    db 0, 0, 2, 46, 2, 46, 46, 46, 46, 46, 46, 2, 46, 2, 0, 0
    db 0, 2, 46, 2, 46, 46, 46, 46, 46, 46, 46, 46, 2, 46, 2, 0
    db 0, 2, 2, 46, 2, 46, 46, 46, 46, 46, 46, 2, 46, 2, 2, 0
    db 2, 2, 46, 46, 46, 2, 46, 46, 46, 46, 2, 46, 46, 46, 2, 2
    db 2, 46, 46, 46, 46, 46, 2, 2, 2, 2, 46, 46, 46, 46, 46, 2
    db 2, 2, 2, 46, 46, 2, 46, 46, 46, 46, 2, 46, 46, 2, 2, 2
    db 3, 3, 2, 2, 2, 46, 46, 46, 46, 46, 46, 2, 2, 2, 3, 3
    db 2, 3, 3, 3, 2, 46, 46, 46, 46, 46, 46, 2, 3, 3, 3, 2
    db 0, 2, 2, 3, 3, 2, 2, 2, 2, 2, 2, 3, 3, 2, 2, 0
    db 0, 0, 0, 2, 3, 3, 3, 3, 3, 3, 3, 3, 2, 0, 0, 0
    db 0, 0, 0, 0, 2, 2, 3, 3, 3, 3, 2, 2, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 2, 2, 2, 2, 0, 0, 0, 0, 0, 0

; SUPER MARIO MODEL (16 x 32)
SuperMarioModel:
    db 0, 0, 0, 0, 0, 0, 5, 5, 5, 5, 20, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 5, 5, 5, 5, 5, 5, 18, 0, 0, 0, 0, 0
    db 0, 0, 0, 20, 5, 5, 5, 5, 5, 18, 18, 0, 0, 0, 0, 0
    db 0, 0, 0, 5, 5, 5, 20, 20, 20, 5, 5, 5, 21, 21, 0, 0
    db 0, 0, 0, 17, 17, 17, 14, 15, 2, 14, 14, 14, 0, 0, 0, 0
    db 0, 0, 17, 15, 15, 17, 14, 15, 2, 2, 14, 14, 14, 14, 0, 0
    db 0, 0, 17, 14, 14, 17, 17, 14, 14, 14, 15, 14, 14, 14, 14, 0
    db 0, 17, 17, 14, 14, 17, 17, 14, 14, 14, 2, 14, 14, 14, 14, 0
    db 0, 17, 17, 14, 14, 15, 15, 15, 2, 2, 2, 2, 2, 2, 0, 0
    db 0, 17, 17, 17, 15, 14, 14, 14, 14, 2, 2, 2, 2, 2, 0, 0
    db 0, 0, 0, 17, 17, 15, 14, 14, 14, 14, 14, 14, 14, 0, 0, 0
    db 0, 0, 0, 0, 6, 15, 14, 14, 14, 14, 20, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 5, 6, 5, 5, 5, 5, 6, 5, 0, 0, 0, 0
    db 0, 0, 0, 5, 5, 6, 5, 5, 5, 5, 6, 5, 5, 0, 0, 0
    db 0, 0, 20, 5, 5, 6, 5, 5, 5, 5, 6, 5, 5, 20, 0, 0
    db 0, 5, 5, 20, 20, 6, 5, 5, 5, 5, 6, 20, 20, 5, 5, 0
    db 0, 5, 5, 20, 6, 6, 5, 5, 5, 5, 6, 6, 20, 5, 5, 0
    db 5, 5, 5, 20, 6, 6, 5, 5, 5, 5, 6, 6, 20, 5, 5, 5
    db 5, 5, 5, 20, 6, 16, 6, 6, 6, 6, 16, 6, 20, 5, 5, 5
    db 5, 5, 5, 20, 6, 18, 6, 6, 6, 6, 18, 6, 20, 5, 5, 5
    db 15, 15, 15, 15, 6, 16, 6, 6, 6, 6, 16, 6, 15, 15, 15, 15
    db 14, 14, 14, 15, 6, 6, 6, 6, 6, 6, 6, 6, 15, 14, 14, 14
    db 0, 14, 14, 15, 6, 6, 6, 6, 6, 6, 6, 6, 15, 14, 14, 0
    db 0, 14, 14, 16, 6, 6, 6, 6, 6, 6, 6, 6, 16, 14, 14, 0
    db 0, 0, 16, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 16, 0, 0
    db 0, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 0
    db 0, 6, 6, 6, 6, 6, 6, 0, 0, 6, 6, 6, 6, 6, 6, 0
    db 0, 6, 6, 6, 6, 6, 0, 0, 0, 0, 6, 6, 6, 6, 6, 0
    db 0, 6, 6, 6, 6, 6, 0, 0, 0, 0, 6, 6, 6, 6, 6, 0
    db 0, 0, 19, 19, 19, 19, 0, 0, 0, 0, 19, 19, 19, 19, 0, 0
    db 0, 0, 8, 8, 8, 8, 0, 0, 0, 0, 8, 8, 8, 8, 0, 0
    db 8, 8, 8, 8, 8, 8, 0, 0, 0, 0, 8, 8, 8, 8, 8, 8

CoinModel:
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 22, 22, 22, 22, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 22, 26, 26, 26, 26, 22, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 22, 26, 26, 26, 26, 26, 26, 22, 0, 0, 0, 0
    db 0, 0, 0, 0, 27, 25, 25, 25, 25, 25, 25, 29, 0, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 22, 27, 25, 25, 25, 25, 25, 25, 29, 22, 0, 0, 0
    db 0, 0, 0, 0, 27, 25, 25, 25, 25, 25, 25, 29, 0, 0, 0, 0
    db 0, 0, 0, 0, 22, 25, 25, 25, 25, 25, 25, 22, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 22, 25, 25, 25, 25, 22, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 22, 22, 22, 22, 0, 0, 0, 0, 0, 0
    db 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

MushroomModel:
    db 0,0,0,0,0,2,2,2,2,2,2,0,0,0,0,0
    db 0,0,0,2,2,5,5,5,5,5,5,2,2,0,0,0
    db 0,0,2,5,5,5,3,3,3,3,5,5,5,2,0,0
    db 0,2,5,5,5,3,3,3,3,3,3,5,5,5,2,0
    db 0,2,5,5,5,5,3,3,3,3,5,5,5,5,2,0
    db 2,5,5,5,5,5,5,5,5,5,5,5,5,5,5,2
    db 2,5,5,3,3,3,5,5,5,5,3,3,3,5,5,2
    db 2,5,3,3,3,3,5,5,5,3,3,3,3,3,5,2
    db 0,2,5,5,5,5,5,5,5,5,5,5,5,5,2,0
    db 0,0,2,2,2,2,2,2,2,2,2,2,2,2,0,0
    db 0,0,0,2,4,4,4,4,4,4,4,4,2,0,0,0
    db 0,0,0,2,4,4,2,4,4,2,4,4,2,0,0,0
    db 0,0,0,2,4,4,2,4,4,2,4,4,2,0,0,0
    db 0,0,0,2,4,4,4,4,4,4,4,4,2,0,0,0
    db 0,0,0,2,4,4,4,4,4,4,4,4,2,0,0,0
    db 0,0,0,0,2,2,2,2,2,2,2,2,0,0,0,0
FlatGoombaModel:
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,1,1,1,1,1,1,1,1,1,1,0,0,0
    db 0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0
    db 1,2,2,3,3,1,1,1,1,3,3,2,2,2,1,1
    db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1
    db 0,0,2,2,2,2,0,0,0,0,2,2,2,2,0,0

MarioJumpModel:
    db 0,0,0,0,0,0,5,5,5,5,5,5,0,0,0,0
    db 0,0,0,0,0,5,5,5,5,5,5,5,5,5,5,0
    db 0,0,0,0,0,8,8,8,4,4,4,2,4,0,0,0
    db 0,0,0,0,8,4,8,4,4,4,4,2,4,4,4,0
    db 0,0,0,0,8,4,8,8,4,4,4,4,2,4,4,4
    db 0,0,0,0,8,8,4,4,4,4,4,2,2,2,2,0
    db 0,0,0,0,0,0,4,4,4,4,4,4,4,4,0,0
    db 0,0,0,0,0,5,5,6,5,5,5,5,0,0,0,0
    db 0,0,0,0,5,5,5,6,5,5,6,5,5,5,0,0
    db 0,0,0,5,5,5,5,6,6,6,6,5,5,5,5,0
    db 0,0,0,4,4,5,6,9,6,6,9,6,5,4,4,0
    db 0,0,0,4,4,4,6,6,0,0,6,6,6,0,0,0
    db 0,0,0,4,4,6,6,6,0,0,0,0,7,7,7,0
    db 0,0,0,0,0,6,6,6,0,0,0,0,7,7,7,7
    db 0,0,0,0,7,7,7,0,0,0,0,0,0,0,0,0
    db 0,0,0,7,7,7,7,0,0,0,0,0,0,0,0,0

MarioWalkModel:
    db 0,0,0,0,0,0,5,5,5,5,5,5,0,0,0,0
    db 0,0,0,0,0,5,5,5,5,5,5,5,5,5,5,0
    db 0,0,0,0,0,8,8,8,4,4,4,2,4,0,0,0
    db 0,0,0,0,8,4,8,4,4,4,4,2,4,4,4,0
    db 0,0,0,0,8,4,8,8,4,4,4,4,2,4,4,4
    db 0,0,0,0,8,8,4,4,4,4,4,2,2,2,2,0
    db 0,0,0,0,0,0,4,4,4,4,4,4,4,4,0,0
    db 0,0,0,0,0,5,5,6,5,5,5,5,0,0,0,0
    db 0,0,0,0,5,5,5,6,5,5,6,5,5,5,0,0
    db 0,0,0,5,5,5,5,6,6,6,6,5,5,5,5,0
    db 0,0,0,4,4,5,6,9,6,6,9,6,5,4,4,0
    db 0,0,0,4,4,4,6,6,6,6,6,6,6,4,4,0
    db 0,0,0,4,4,6,6,6,0,0,6,6,6,0,0,0
    db 0,0,0,0,0,6,6,6,0,0,0,0,7,7,7,0
    db 0,0,0,0,7,7,7,0,0,0,0,0,7,7,7,7
    db 0,0,0,7,7,7,7,0,0,0,0,0,0,0,0,0

SuperMarioJumpModel:
    db 0,0,0,0,0,0,5,5,5,5,20,0,0,0,0,0
    db 0,0,0,0,5,5,5,5,5,5,18,0,0,0,0,0
    db 0,0,0,20,5,5,5,5,5,18,18,0,0,0,0,0
    db 0,0,0,5,5,5,20,20,20,5,5,5,21,21,0,0
    db 0,0,0,17,17,17,14,15,2,14,14,14,0,0,0,0
    db 0,0,17,15,15,17,14,15,2,2,14,14,14,14,0,0
    db 0,0,17,14,14,17,17,14,14,14,15,14,14,14,14,0
    db 0,17,17,14,14,17,17,14,14,14,2,14,14,14,14,0
    db 0,17,17,14,14,15,15,15,2,2,2,2,2,2,0,0
    db 0,17,17,17,15,14,14,14,14,2,2,2,2,2,0,0
    db 0,0,0,17,17,15,14,14,14,14,14,14,14,0,0,0
    db 0,0,0,0,6,15,14,14,14,14,20,0,0,0,0,0
    db 0,0,0,0,5,6,5,5,5,5,6,5,0,0,0,0
    db 0,0,0,5,5,6,5,5,5,5,6,5,5,0,0,0
    db 0,0,20,5,5,6,5,5,5,5,6,5,5,20,0,0
    db 0,5,5,20,20,6,5,5,5,5,6,20,20,5,5,0
    db 0,5,5,20,6,6,5,5,5,5,6,6,20,5,5,0
    db 5,5,5,20,6,6,5,5,5,5,6,6,20,5,5,5
    db 5,5,5,20,6,16,6,6,6,6,16,6,20,5,5,5
    db 5,5,5,20,6,18,6,6,6,6,18,6,20,5,5,5
    db 15,15,15,15,6,16,6,6,6,6,16,6,15,15,15,15
    db 14,14,14,15,6,6,6,6,6,6,6,6,15,14,14,14
    db 0,14,14,15,6,6,6,6,6,6,6,6,15,14,14,0
    db 0,14,14,16,6,6,6,6,6,6,6,6,16,14,14,0
    db 0,0,16,6,6,6,6,6,6,6,6,6,6,16,0,0
    db 0,6,6,6,6,6,6,6,6,6,6,6,6,6,6,0
    db 0,6,6,6,6,6,6,0,0,6,6,6,6,6,6,0
    db 0,6,6,6,6,6,0,0,0,0,19,19,19,19,0,0
    db 0,6,6,6,6,6,0,0,0,0,8,8,8,8,0,0
    db 0,0,19,19,19,19,0,0,0,0,8,8,8,8,8,8
    db 0,0,8,8,8,8,0,0,0,0,0,0,0,0,0,0
    db 8,8,8,8,8,8,0,0,0,0,0,0,0,0,0,0

SuperMarioWalkModel:
    db 0,0,0,0,0,0,5,5,5,5,20,0,0,0,0,0
    db 0,0,0,0,5,5,5,5,5,5,18,0,0,0,0,0
    db 0,0,0,20,5,5,5,5,5,18,18,0,0,0,0,0
    db 0,0,0,5,5,5,20,20,20,5,5,5,21,21,0,0
    db 0,0,0,17,17,17,14,15,2,14,14,14,0,0,0,0
    db 0,0,17,15,15,17,14,15,2,2,14,14,14,14,0,0
    db 0,0,17,14,14,17,17,14,14,14,15,14,14,14,14,0
    db 0,17,17,14,14,17,17,14,14,14,2,14,14,14,14,0
    db 0,17,17,14,14,15,15,15,2,2,2,2,2,2,0,0
    db 0,17,17,17,15,14,14,14,14,2,2,2,2,2,0,0
    db 0,0,0,17,17,15,14,14,14,14,14,14,14,0,0,0
    db 0,0,0,0,6,15,14,14,14,14,20,0,0,0,0,0
    db 0,0,0,0,5,6,5,5,5,5,6,5,0,0,0,0
    db 0,0,0,5,5,6,5,5,5,5,6,5,5,0,0,0
    db 0,0,20,5,5,6,5,5,5,5,6,5,5,20,0,0
    db 0,5,5,20,20,6,5,5,5,5,6,20,20,5,5,0
    db 0,5,5,20,6,6,5,5,5,5,6,6,20,5,5,0
    db 5,5,5,20,6,6,5,5,5,5,6,6,20,5,5,5
    db 5,5,5,20,6,16,6,6,6,6,16,6,20,5,5,5
    db 5,5,5,20,6,18,6,6,6,6,18,6,20,5,5,5
    db 15,15,15,15,6,16,6,6,6,6,16,6,15,15,15,15
    db 14,14,14,15,6,6,6,6,6,6,6,6,15,14,14,14
    db 0,14,14,15,6,6,6,6,6,6,6,6,15,14,14,0
    db 0,14,14,16,6,6,6,6,6,6,6,6,16,14,14,0
    db 0,0,16,6,6,6,6,6,6,6,6,6,6,16,0,0
    db 0,6,6,6,6,6,6,6,6,6,6,6,6,6,6,0
    db 0,6,6,6,6,6,6,0,0,6,6,6,6,6,6,0
    db 0,6,6,6,6,6,0,0,0,0,6,6,6,6,6,0
    db 0,6,6,6,6,6,0,0,0,0,19,19,19,19,0,0
    db 0,0,19,19,19,19,0,0,0,0,8,8,8,8,0,0
    db 0,0,8,8,8,8,0,0,0,0,8,8,8,8,8,8
    db 8,8,8,8,8,8,0,0,0,0,0,0,0,0,0,0

; MODULE 05 DATA - Frame Buffer and Block Operations
BufferSegment      dw 0

; MODULE 06 DATA - Camera and Scrolling
CameraX            dw 0
VisibleColumns     dw 20
MapStartX          dw 0

; MODULE 07 DATA - Keyboard Interrupt Handler
KeyboardInstalled db 0
KeyStateTable:
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
MenuAction db 0
LastDirection db 1
DebugTimePressed db 0
DebugCoinsPressed db 0
PausePressed db 0
EnterPressed db 0
OldKeyboardOffset  dw 0
OldKeyboardSegment dw 0

; MODULE 08 DATA - Timer and Game Clock
OldTimerOffset dw 0
OldTimerSegment dw 0
TimerTicks dw 0
FrameElapsed dw 1
ClockPhaseHigh dw 0
ClockPhaseLow dw 0
TimeLeft dw StartingTime
LastTick           dw 0FFFFh

; MODULE 09 DATA - Player Movement and Physics
PlayerXFrac db 0
FacingLeft db 0
VelocityX dw 0
PlayerHeight dw 16
PreviousFeet dw 160
Health db 1
DeadFlag db 0
Invulnerable db 0
StompChain db 0
JumpLatch          db 0
Grounded           db 1
PlayerX            dw 32
PlayerY            dw 144
PlayerYFP          dw 36864
VelocityY          dw 0
TargetYFP          dw 0
TargetY            dw 0

; MODULE 11 DATA - Enemies and Shells
InitialEnemyTable:
    dw 190, 144, -1
    db 1,1,0,0,0,0
    dw 345, 144, -1
    db 1,1,0,0,0,0
    dw 405, 144, -1
    db 2,1,0,0,0,0
    dw 512, 144, -1
    db 1,1,0,0,0,0
    dw 672, 144, -1
    db 1,1,0,0,0,0
    dw 752, 144, -1
    db 2,1,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
EnemyTable:
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

; MODULE 12 DATA - Blocks, Coins and Power-ups
PendingGrowth db 0
CoinPopTimer db 0
CoinPopX dw 0
CoinPopY dw 0

; MODULE 13 DATA - Score, Health, Lives and HUD
Lives db StartingLives
Coins db 0
ScoreLow dw 0
ScoreHigh dw 0
StompPoints: dw 100,200,400,500,800,1000,2000,4000,5000,8000
HUDTextTable:
    dw PracticeHUDText, 0000h, ColourBlack
    dw HUDWorldText, 0110h, ColourBlack
    dw HUDTimesSymbol, 0108h, ColourBlack
    dw HUDTimesSymbol, 011Eh, ColourBlack
    dw PracticeScore, 0100h, ColourBlack
    dw PracticeCoins, 0109h, ColourBlack
    dw PracticeLives, 011Fh, ColourBlack
    dw HUDTimeText, 0118h, ColourBlack
    dw 0

PracticeHUDText db 'SCORE   COINS   WORLD   TIME  LIVES HP',0
HUDWorldText db '1-1',0
HUDTimesSymbol db 'x',0
HUDTimeText db '300',0
HeartFilled db 0,66h,0FFh,0FFh,7Eh,3Ch,18h,0
HeartOutline db 0,66h,99h,81h,42h,24h,18h,0
PracticeScore db '000000',0
PracticeCoins db '00',0
PracticeLives db '03',0

; 128 ASCII glyphs, each 8 bytes (bit 7 is the left pixel).
FontData:
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 0
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 1
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 2
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 3
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 4
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 5
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 6
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 7
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 8
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 9
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 10
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 11
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 12
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 13
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 14
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 15
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 16
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 17
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 18
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 19
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 20
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 21
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 22
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 23
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 24
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 25
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 26
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 27
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 28
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 29
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 30
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 31
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 32
    db 0, 16, 16, 16, 16, 16, 0, 16 ; ASCII 33
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 34
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 35
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 36
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 37
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 38
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 39
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 40
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 41
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 42
    db 0, 0, 16, 16, 124, 16, 16, 0 ; ASCII 43
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 44
    db 0, 0, 0, 0, 124, 0, 0, 0 ; ASCII 45
    db 0, 0, 0, 0, 0, 0, 16, 16 ; ASCII 46
    db 0, 4, 8, 8, 16, 32, 32, 64 ; ASCII 47
    db 0, 56, 68, 76, 84, 100, 68, 56 ; ASCII 48
    db 0, 16, 48, 16, 16, 16, 16, 56 ; ASCII 49
    db 0, 56, 68, 4, 8, 16, 32, 124 ; ASCII 50
    db 0, 120, 4, 4, 56, 4, 4, 120 ; ASCII 51
    db 0, 8, 24, 40, 72, 124, 8, 8 ; ASCII 52
    db 0, 124, 64, 64, 120, 4, 4, 120 ; ASCII 53
    db 0, 56, 64, 64, 120, 68, 68, 56 ; ASCII 54
    db 0, 124, 4, 8, 16, 32, 32, 32 ; ASCII 55
    db 0, 56, 68, 68, 56, 68, 68, 56 ; ASCII 56
    db 0, 56, 68, 68, 60, 4, 4, 56 ; ASCII 57
    db 0, 0, 16, 16, 0, 16, 16, 0 ; ASCII 58
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 59
    db 0, 4, 8, 16, 32, 16, 8, 4 ; ASCII 60
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 61
    db 0, 64, 32, 16, 8, 16, 32, 64 ; ASCII 62
    db 0, 56, 68, 4, 8, 16, 0, 16 ; ASCII 63
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 64
    db 0, 56, 68, 68, 124, 68, 68, 68 ; ASCII 65
    db 0, 120, 68, 68, 120, 68, 68, 120 ; ASCII 66
    db 0, 60, 64, 64, 64, 64, 64, 60 ; ASCII 67
    db 0, 120, 68, 68, 68, 68, 68, 120 ; ASCII 68
    db 0, 124, 64, 64, 120, 64, 64, 124 ; ASCII 69
    db 0, 124, 64, 64, 120, 64, 64, 64 ; ASCII 70
    db 0, 60, 64, 64, 92, 68, 68, 60 ; ASCII 71
    db 0, 68, 68, 68, 124, 68, 68, 68 ; ASCII 72
    db 0, 56, 16, 16, 16, 16, 16, 56 ; ASCII 73
    db 0, 28, 8, 8, 8, 72, 72, 48 ; ASCII 74
    db 0, 68, 72, 80, 96, 80, 72, 68 ; ASCII 75
    db 0, 64, 64, 64, 64, 64, 64, 124 ; ASCII 76
    db 0, 68, 108, 84, 84, 68, 68, 68 ; ASCII 77
    db 0, 68, 100, 84, 76, 68, 68, 68 ; ASCII 78
    db 0, 56, 68, 68, 68, 68, 68, 56 ; ASCII 79
    db 0, 120, 68, 68, 120, 64, 64, 64 ; ASCII 80
    db 0, 56, 68, 68, 68, 84, 72, 52 ; ASCII 81
    db 0, 120, 68, 68, 120, 80, 72, 68 ; ASCII 82
    db 0, 60, 64, 64, 56, 4, 4, 120 ; ASCII 83
    db 0, 124, 16, 16, 16, 16, 16, 16 ; ASCII 84
    db 0, 68, 68, 68, 68, 68, 68, 56 ; ASCII 85
    db 0, 68, 68, 68, 68, 68, 40, 16 ; ASCII 86
    db 0, 68, 68, 68, 84, 84, 108, 68 ; ASCII 87
    db 0, 68, 68, 40, 16, 40, 68, 68 ; ASCII 88
    db 0, 68, 68, 40, 16, 16, 16, 16 ; ASCII 89
    db 0, 124, 4, 8, 16, 32, 64, 124 ; ASCII 90
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 91
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 92
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 93
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 94
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 95
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 96
    db 0, 56, 68, 68, 124, 68, 68, 68 ; ASCII 97
    db 0, 120, 68, 68, 120, 68, 68, 120 ; ASCII 98
    db 0, 60, 64, 64, 64, 64, 64, 60 ; ASCII 99
    db 0, 120, 68, 68, 68, 68, 68, 120 ; ASCII 100
    db 0, 124, 64, 64, 120, 64, 64, 124 ; ASCII 101
    db 0, 124, 64, 64, 120, 64, 64, 64 ; ASCII 102
    db 0, 60, 64, 64, 92, 68, 68, 60 ; ASCII 103
    db 0, 68, 68, 68, 124, 68, 68, 68 ; ASCII 104
    db 0, 56, 16, 16, 16, 16, 16, 56 ; ASCII 105
    db 0, 28, 8, 8, 8, 72, 72, 48 ; ASCII 106
    db 0, 68, 72, 80, 96, 80, 72, 68 ; ASCII 107
    db 0, 64, 64, 64, 64, 64, 64, 124 ; ASCII 108
    db 0, 68, 108, 84, 84, 68, 68, 68 ; ASCII 109
    db 0, 68, 100, 84, 76, 68, 68, 68 ; ASCII 110
    db 0, 56, 68, 68, 68, 68, 68, 56 ; ASCII 111
    db 0, 120, 68, 68, 120, 64, 64, 64 ; ASCII 112
    db 0, 56, 68, 68, 68, 84, 72, 52 ; ASCII 113
    db 0, 120, 68, 68, 120, 80, 72, 68 ; ASCII 114
    db 0, 60, 64, 64, 56, 4, 4, 120 ; ASCII 115
    db 0, 124, 16, 16, 16, 16, 16, 16 ; ASCII 116
    db 0, 68, 68, 68, 68, 68, 68, 56 ; ASCII 117
    db 0, 68, 68, 68, 68, 68, 40, 16 ; ASCII 118
    db 0, 68, 68, 68, 84, 84, 108, 68 ; ASCII 119
    db 0, 0, 0, 68, 40, 16, 40, 68 ; ASCII 120
    db 0, 68, 68, 40, 16, 16, 16, 16 ; ASCII 121
    db 0, 124, 4, 8, 16, 32, 64, 124 ; ASCII 122
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 123
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 124
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 125
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 126
    db 0, 0, 0, 0, 0, 0, 0, 0 ; ASCII 127

; MODULE 14 DATA - Game States, Screens and Menus
MenuHeadingTable:
    dw MenuTitleText, 040Bh, 28
    dw MenuPromptText, 080Bh, 27
    dw 0

MenuExitChoiceTable:
    dw MenuStartText, 0B10h, 3
    dw MenuExitSelectedText, 0D10h, 26
    dw 0

MenuStartChoiceTable:
    dw MenuStartSelectedText, 0B10h, 26
    dw MenuExitText, 0D10h, 3
    dw 0

MenuFooterTable:
    dw MenuHelpText, 1107h, 28
    dw MenuTeamText, 1802h, ColourWhite
    dw 0

PauseTextTable:
    dw PauseTitle, 0B10h, 3
    dw PauseHelp, 0D09h, 3
    dw 0

LifeLostTextTable:
    dw LifeLostTitle, 070Eh, 3
    dw LifeWorld, 0910h, 3
    dw LifeCountLabel, 0D13h, 3
    dw ResultLives, 0D15h, 3
    dw 0

GameOverTextTable:
    dw GameOverTitle, 060Fh, 3
    dw FinalScoreLabel, 0B0Dh, 3
    dw ResultScore, 0D11h, 9
    dw GameOverCoinsLabel, 0F0Bh, ColourWhite
    dw ResultCoins, 0F12h, 9
    dw GameOverTimeLabel, 0F17h, ColourWhite
    dw ResultTime, 0F1Dh, 9
    dw ReturnHelp, 120Bh, 3
    dw 0

CompleteTextTable:
    dw CompleteTitle, 050Dh, 3
    dw BaseScoreLabel, 0809h, 3
    dw ResultBase, 0819h, 9
    dw ResultCoinsLabel, 0A09h, 3
    dw ResultCoins, 0A19h, 9
    dw ResultTimeLabel, 0C09h, 3
    dw ResultTime, 0C19h, 9
    dw BonusLabel, 0E09h, 3
    dw ResultBonus, 0E19h, 9
    dw FinalScoreLabel, 1009h, 3
    dw ResultScore, 1019h, 9
    dw ReturnHelp, 130Bh, 3
    dw 0

; Panel geometry records: buffer offset, width, height.
PausePanelGeometry dw 25648, 224, 40
ResultPanelGeometry dw 6432, 256, 160

StateTable: dw StateTitle,StatePlaying,StatePaused,StateDying,StateLifeLost,StateWin,StateComplete,StateGameOver,StateExit
GameState db 0
PendingSteps dw 0
PauseTitle db ' PAUSED ',0
PauseHelp db 'P: RESUME   ESC: TITLE',0
LifeLostTitle db 'LIFE LOST',0
LifeWorld db 'WORLD 1-1',0
LifeCountLabel db 'x ',0
GameOverTitle db 'GAME OVER',0
GameOverCoinsLabel db 'COINS:',0
GameOverTimeLabel db 'TIME:',0
CompleteTitle db 'LEVEL COMPLETE',0
BaseScoreLabel db 'SCORE',0
ResultCoinsLabel db 'COINS',0
ResultTimeLabel db 'TIME LEFT',0
BonusLabel db 'TIME BONUS x50',0
FinalScoreLabel db 'FINAL SCORE',0
ReturnHelp db 'ENTER: TITLE',0
ResultLives db '00',0
ResultScore db '000000',0
ResultBase db '000000',0
ResultCoins db '00',0
ResultTime db '000',0
ResultBonus db '00000',0
MenuSelection      db 0
MenuTitleText         db 'SUPER MARIO ENGINE',0
MenuTeamText db 'TEAM: M Ahmad, M Inshal, Abdul Basit',0
MenuPromptText        db 'CHOOSE AN OPTION',0
MenuStartText         db '  START  ',0
MenuStartSelectedText db '> START <',0
MenuExitText          db '  EXIT   ',0
MenuExitSelectedText  db '> EXIT  <',0
MenuHelpText          db 'UP/DOWN ENTER   C: COLOURS',0

; MODULE 15 DATA - Win, Lose, Restart and Clean Exit
StateTicks dw 0
DeathVelocity dw 0
WinStage db 0
WinBaseY dw 144
WinSlideStep dw 0
HidePlayer db 0
TimeBonus dw 0
PreBonusLow dw 0
PreBonusHigh dw 0

; MODULE 01 DATA - Private program stack (must remain last)
ProgramStack:
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
    db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
StackTop:
