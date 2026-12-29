; CSE341 Project - Operation: Safe Bunker (Group 12)
; Two soldiers race to the bunker. 2 players or player vs computer, best of 3.

.MODEL SMALL

; ---------- macros ----------
PRINT MACRO MSG                ; print a string that ends with $
LEA DX,MSG
MOV AH,9
INT 21H
ENDM

PRINT_CHAR MACRO SYM           ; print one character
MOV DL,SYM
MOV AH,2
INT 21H
ENDM

PRINT_BYTE MACRO VALUE         ; print a DB variable as a number
MOV AL,VALUE
MOV AH,0
CALL PRINT_NUM
ENDM

NEWLINE MACRO                  ; go to the next line
MOV AH,2
MOV DL,0DH
INT 21H
MOV DL,0AH
INT 21H
ENDM

GOTO MACRO ROW,COL             ; move the cursor to a place on the screen
MOV DH,ROW
MOV DL,COL
MOV BH,0
MOV AH,2
INT 10H
ENDM

CLEAR MACRO FIRST,LAST         ; clear some rows, the cursor goes to the first one
MOV CH,FIRST
MOV DH,LAST
CALL CLEAR_ROWS
ENDM

PANEL_NUM MACRO ROW,VALUE      ; print a number in the panel of soldier BX
MOV DH,ROW
MOV DL,12
CALL GOTO_PANEL
PRINT_BYTE VALUE
PRINT SPACES
ENDM

.STACK 100H

.DATA

; ---------- battlefield ----------
; 0 = empty, 1 = small mine, 2 = heavy mine, 3 = seal
; 4 = bonus, 5 = supply crate, 6 = safe zone
; index 0 is the starting camp (safe), then 10 steps in every row
MAP50   DB 6
        DB 0,0,5,0,1,0,3,0,1,4
        DB 0,0,2,0,6,0,1,5,0,4
        DB 0,2,0,1,3,0,5,0,1,6
        DB 0,2,4,0,1,0,5,1,0,3
        DB 0,2,4,0,6,1,2,0,1,0
MAP100  DB 6
        DB 0,0,5,0,1,0,3,0,1,4
        DB 0,0,2,0,6,0,5,0,0,4
        DB 0,2,0,0,3,0,5,0,1,6
        DB 0,2,4,0,5,0,0,1,0,3
        DB 0,2,0,4,6,1,0,0,0,5
        DB 0,1,0,4,0,0,0,5,3,0
        DB 6,0,1,0,2,0,4,0,0,5
        DB 0,0,0,3,1,0,4,5,2,0
        DB 6,1,0,5,0,2,0,0,4,0
        DB 3,0,2,0,5,6,1,0,0,0
BOARD   DB 101 DUP(0)          ; the map being played (copied and shuffled every round)
KNOWN   DB 101 DUP(0)          ; 1 = this step is uncovered, 0 = it shows ?
SYMBOLS DB '.mMSBCZ'           ; what to print for code 0 to 6

; ---------- soldiers (index 0 = player 1, index 1 = player 2) ----------
NAMES   DB 22 DUP('$')         ; 2 names, 11 bytes each
POS     DB 2 DUP(0)            ; current step
LIVES   DB 2 DUP(3)
SEAL    DB 2 DUP(0)            ; protected moves left
SAFE    DB 2 DUP(0)            ; last safe zone reached
COINS   DB 2 DUP(20)
REROLL  DB 2 DUP(1)            ; 1 = ready, 0 = used
SHIELD  DB 2 DUP(1)            ; 1 = ready, 2 = on, 0 = used
DODGES  DB 2 DUP(2)            ; free dodges left
DODGED  DB 2 DUP(0)            ; 1 = did not move, no airstrike until the next turn
WINS    DB 2 DUP(0)

; ---------- game variables ----------
MODE    DB 1                   ; 1 = two players, 2 = vs computer
FINISH  DB 50                  ; step number of the bunker
ROWLEN  DB 10                  ; steps in one row of the map (10 or 20)
TIMER   DB 27                  ; turns left before the air raid
ROUND   DB 1
DICE    DB 0
SEED    DB 0                   ; helps the dice change every time
BOOSTED DB 0                   ; 1 = already boosted in this turn
FOUND   DB 0                   ; new steps uncovered by the scout
WINNER  DB 0                   ; 0 = nobody yet, 1, 2, or 3 = draw

; ---------- messages ----------
COMP    DB 'Computer$$$'       ; 11 bytes, same as one name
STATE   DB 'used $','ready$','ON   $'     ; 6 bytes each, for 0, 1 and 2
SPACES  DB '  $'               ; removes the old digits of a number
MENU1   DB '=== OPERATION: SAFE BUNKER ===',0DH,0AH,0DH,0AH
        DB '1. Two players',0DH,0AH
        DB '2. Player vs Computer',0DH,0AH
        DB '3. How to play',0DH,0AH
        DB '4. Exit',0DH,0AH,0DH,0AH
        DB 'Choose: $'
HELP1   DB 'Reach the bunker (E) before the other soldier.',0DH,0AH
        DB 'The map is hidden (?) and it changes every round.',0DH,0AH,0DH,0AH
        DB 'm = small mine, 5 steps back and lose 1 life',0DH,0AH
        DB 'M = heavy mine, 10 steps back and lose 1 life',0DH,0AH
        DB 'S = seal, no mine or airstrike can hurt you for 4 moves',0DH,0AH
        DB 'B = bonus, jump 5 steps forward and never onto a mine',0DH,0AH
        DB 'C = supply crate, 10 coins',0DH,0AH
        DB 'Z = safe zone, no airstrike here, and you never go back past it',0DH,0AH,0DH,0AH
        DB 'Boost = extra steps, Re-roll = new dice, Shield = stops the next mine',0DH,0AH
        DB 'Airstrike = enemy goes 5 steps back, Scout = uncovers the next 6 steps',0DH,0AH
        DB 'Dodge = do not move, and no airstrike until your next turn',0DH,0AH,0DH,0AH
        DB 'You lose the round if all 3 lives are gone.',0DH,0AH
        DB 'When the air raid starts, the soldier closest to the bunker wins.',0DH,0AH
        DB 'First to win 2 rounds is the champion.',0DH,0AH,'$'
ASKLEN  DB 'Battlefield: 1 = 50 steps, 2 = 100 steps: $'
ASKN1   DB 'Name of player 1 (max 10 letters): $'
ASKN2   DB 'Name of player 2 (max 10 letters): $'
WRONG   DB 0DH,0AH,'Wrong key, try again: $'
ANYKEY  DB 0DH,0AH,'Press any key to continue...$'

; the page of a round: title in row 0, map in rows 1 to 5, panels in rows 6 to 15
; dice and menu in rows 16 to 18, answer in row 19, last moves in rows 20 to 23
; row 24 stays empty, because printing there moves the whole screen up
TITLE1  DB 'ROUND      Air raid in    turns     Bunker at step $'
QROW    DB '?  ?  ?  ?  ?  ?  ?  ?  ?  ?  $'      ; 10 hidden steps
PANEL   DB '----------------------------------------------------------------------------',0DH,0AH
        DB '                         |                              m mine: 5 back',0DH,0AH
        DB '  Step                   |    Step                      M mine: 10 back',0DH,0AH
        DB '  Lives                  |    Lives                     S seal: 4 moves',0DH,0AH
        DB '  Coins                  |    Coins                     B bonus: 5 ahead',0DH,0AH
        DB '  Seal                   |    Seal                      C crate: 10 coins',0DH,0AH
        DB '  Shield                 |    Shield                    Z safe zone',0DH,0AH
        DB '  Re-roll                |    Re-roll                   E bunker',0DH,0AH
        DB '  Dodge                  |    Dodge                     ? unknown',0DH,0AH
        DB '----------------------------------------------------------------------------$'
SCOUT   DB 'Scout  1:.  2:.  3:.  4:.  5:.  6:.$'   ; the dots are changed by SCOUT_VIEW
M_WAIT  DB 'Preparing the battlefield...$'
M_ROLL  DB 'Press any key to roll the dice...$'
M_DICE  DB 'Dice: $'
M_LAND  DB '  -> step $'
OPTIONS DB '1.Move  2.Boost +1 (10)  3.Boost +2 (20)  4.Re-roll  5.Shield',0DH,0AH
        DB '6.Airstrike (15)  7.Scout (10)  8.Dodge (2 free, then 20)  Choose: $'
M_BAD   DB 'Wrong key, try again.$'
M_POOR  DB 'Not enough coins.$'
M_ONCE  DB 'You already boosted in this turn.$'
M_USED  DB 'That lifeline is already used.$'
M_BOOST DB 'Boost: $'
M_REOK  DB 'Re-roll: $'
M_SHON  DB 'Shield on. $'
M_COVER DB 'No airstrike: the enemy has a seal, dodged or is in a safe zone.$'
M_KNOWN DB 'The next 6 steps are already uncovered.$'
M_SCOUT DB 'Scouted. $'
M_DODGE DB 'Dodged and stayed on $'
M_AIR   DB 'Airstrike! Enemy back to $'
M_WITH  DB ': dice $'
M_MOVED DB 'Moved to $'
M_SMINE DB '. Small mine! $'
M_HMINE DB '. Heavy mine! $'
M_SEALD DB 'The seal protected you.$'
M_SHLDD DB 'The shield stopped it.$'
M_HURT  DB 'Lost 1 life, back to $'
M_GSEAL DB '. Got a seal (4 moves).$'
M_BONUS DB '. Bonus! To $'
M_CRATE DB '. Supply crate: +10 coins.$'
M_ZONE  DB '. Safe zone reached.$'
M_BUNK  DB '. Reached the bunker!$'
M_RAID  DB 'The air raid has started! $'
M_OVER  DB 'Round over. Press any key...$'

M_BOARD DB '=== SCOREBOARD ===',0DH,0AH,0DH,0AH,'Round winner: $'
M_WINS  DB '   Wins $'
M_LIVES DB '   Lives $'
M_COINS DB '   Coins $'
M_DRAW  DB 'Nobody (draw)$'
M_CHAMP DB 'CHAMPION OF THE MATCH: $'

.CODE
MAIN PROC

; initialize DS

MOV AX,@DATA
MOV DS,AX

MENU:
CLEAR 0,24
PRINT MENU1
MENU_KEY:
MOV AH,1
INT 21H
CMP AL,'1'
JE TWO_PLAYERS
CMP AL,'2'
JE VS_COMPUTER
CMP AL,'3'
JE HOW_TO
CMP AL,'4'
JE FINISH_GAME
PRINT WRONG
JMP MENU_KEY

HOW_TO:
CLEAR 0,24
PRINT HELP1
PRINT ANYKEY
MOV AH,1
INT 21H
JMP MENU

TWO_PLAYERS:
MOV MODE,1
JMP START_GAME
VS_COMPUTER:
MOV MODE,2
START_GAME:
CALL GET_NAMES
CALL GET_LENGTH
CALL PLAY_MATCH
JMP MENU

FINISH_GAME:

;exit to DOS

MOV AX,4C00H
INT 21H

MAIN ENDP

; =============== MEMBER 1 : features 1, 2, 3 ===============

; ---------- feature 1 : menu, game modes, computer soldier ----------

GET_NAMES PROC
CLEAR 0,24
PRINT ASKN1
MOV BX,0                       ; name 1 starts at NAMES[0]
CALL READ_NAME
CMP MODE,2
JE COPY_COMP
CLEAR 0,24
PRINT ASKN2
MOV BX,11                      ; name 2 starts at NAMES[11]
CALL READ_NAME
RET
COPY_COMP:                     ; player 2 is called Computer
MOV BX,0
MOV CX,11
COPY_LETTER:
MOV AL,COMP[BX]
MOV NAMES[BX+11],AL
INC BX
LOOP COPY_LETTER
RET
GET_NAMES ENDP

READ_NAME PROC
; Input: BX = where the name starts in NAMES
MOV CX,0                       ; CX = letters saved
READ_LETTER:
MOV AH,1
INT 21H
CMP AL,0DH                     ; Enter?
JE NAME_END
CMP AL,8                       ; Backspace?
JE ERASE_LETTER
CMP CX,10                      ; full, ignore the extra letters
JE TOO_LONG
MOV NAMES[BX],AL
INC BX
INC CX
JMP READ_LETTER
ERASE_LETTER:
PRINT_CHAR ' '                 ; remove it from the screen too
CMP CX,0                       ; no letter to erase
JE READ_LETTER
PRINT_CHAR 8
DEC BX
DEC CX
JMP READ_LETTER
TOO_LONG:                      ; remove the extra letter from the screen
PRINT_CHAR 8
PRINT_CHAR ' '
PRINT_CHAR 8
JMP READ_LETTER
NAME_END:
CMP CX,0
JNE NAME_OK
GOTO 0,35                      ; an empty name is not allowed, wait again
JMP READ_LETTER
NAME_OK:
MOV NAMES[BX],'$'              ; end of the string
RET
READ_NAME ENDP

GET_LENGTH PROC
CLEAR 0,24
PRINT ASKLEN
ASK_AGAIN:
MOV AH,1
INT 21H
CMP AL,'1'
JE SHORT_MAP
CMP AL,'2'
JE LONG_MAP
PRINT WRONG
JMP ASK_AGAIN
SHORT_MAP:
MOV FINISH,50
MOV ROWLEN,10
RET
LONG_MAP:
MOV FINISH,100
MOV ROWLEN,20
RET
GET_LENGTH ENDP

COMPUTER_SCOUT PROC
; the computer pays for the scout if it does not know where it will land
MOV BL,POS[SI]
ADD BL,DICE
MOV BH,0
CMP BL,FINISH
JGE NO_SCOUT
CMP KNOWN[BX],1
JE NO_SCOUT
CMP SEAL[SI],0                 ; mines cannot hurt it, so save the coins
JNE NO_SCOUT
CMP SHIELD[SI],2
JE NO_SCOUT
CMP COINS[SI],10
JB NO_SCOUT
CALL USE_SCOUT
CLEAR 19,19
NO_SCOUT:
RET
COMPUTER_SCOUT ENDP

COMPUTER_TURN PROC
; the computer decides what to do after its roll
CMP FOUND,0                    ; did it scout in this turn?
JE THINK
PRINT M_SCOUT
THINK:
MOV BL,POS[SI]
ADD BL,DICE
MOV BH,0                       ; BX = step it will land on
CMP BL,FINISH
JGE COMP_END                   ; it reaches the bunker, just move
CMP SEAL[SI],0
JNE COMP_STRIKE                ; mines cannot hurt it
CMP SHIELD[SI],2
JE COMP_STRIKE
CMP KNOWN[BX],0                ; it does not know this step, so take the risk
JE COMP_STRIKE
CMP BOARD[BX],1
JE COMP_MINE
CMP BOARD[BX],2
JE COMP_MINE
JMP COMP_STRIKE
COMP_MINE:                     ; a mine is there: boost, re-roll, shield or dodge
CMP KNOWN[BX+1],0              ; the next step is unknown, so do not boost
JE COMP_REROLL
CMP BOARD[BX+1],1              ; +1 is useless if the next step is a mine too
JE COMP_REROLL
CMP BOARD[BX+1],2
JE COMP_REROLL
CMP COINS[SI],10
JB COMP_REROLL
MOV CL,1
CALL USE_BOOST
JMP COMP_STRIKE
COMP_REROLL:
CMP REROLL[SI],0
JE COMP_SHIELD
CALL USE_REROLL
JMP THINK                      ; new dice, think again
COMP_SHIELD:
CMP SHIELD[SI],1
JNE COMP_DODGE
CALL USE_SHIELD
JMP COMP_STRIKE
COMP_DODGE:
CMP DODGES[SI],0               ; it only uses the free ones
JE COMP_STRIKE
CALL USE_DODGE
COMP_STRIKE:                   ; airstrike if the enemy is close to the bunker
MOV AL,POS[DI]
ADD AL,15
CMP AL,FINISH
JL COMP_END
CMP COINS[SI],15
JB COMP_END
CALL CHECK_COVER
CMP AL,1
JE COMP_END
CALL USE_AIRSTRIKE
COMP_END:
RET
COMPUTER_TURN ENDP

; ---------- feature 2 : dice, turns, air raid timer ----------

ROLL_DICE PROC
; Output: DICE = 1 to 6
MOV AH,2CH                     ; read the clock: DH = seconds, DL = 1/100 seconds
INT 21H
ADD SEED,DL
ADD SEED,DH
MOV AL,SEED
CMP AL,252                     ; 252 to 255 are not fair, so read the clock again
JAE ROLL_DICE
MOV AH,0
MOV BL,6
DIV BL                         ; AH = remainder, 0 to 5
INC AH
MOV DICE,AH
RET
ROLL_DICE ENDP

CHECK_ROUND PROC
; Output: WINNER = 1, 2 or 3 (draw) if the round is over
DEC TIMER
MOV AL,POS[SI]
CMP AL,FINISH                  ; reached the bunker?
JE SOLDIER_WINS
CMP LIVES[SI],0                ; no life left?
JE ENEMY_WINS
CMP TIMER,0
JE AIR_RAID
RET
AIR_RAID:                      ; the closest soldier wins
CLEAR 16,16
PRINT M_RAID
MOV AL,POS[SI]
CMP AL,POS[DI]
JG SOLDIER_WINS
JL ENEMY_WINS
MOV AL,LIVES[SI]               ; same step, so compare lives
CMP AL,LIVES[DI]
JG SOLDIER_WINS
JL ENEMY_WINS
MOV WINNER,3
RET
SOLDIER_WINS:
MOV AX,SI
INC AL
MOV WINNER,AL
RET
ENEMY_WINS:
MOV AX,DI
INC AL
MOV WINNER,AL
RET
CHECK_ROUND ENDP

; ---------- feature 3 : battlefield and scout view ----------

COPY_MAP PROC
; copies MAP50 or MAP100 into BOARD
PUSH SI
PUSH DI
LEA SI,MAP50
CMP FINISH,50
JE COPY_START
LEA SI,MAP100
COPY_START:
LEA DI,BOARD
MOV CL,FINISH
MOV CH,0
INC CX                         ; +1 for the starting camp
COPY_STEP:
MOV AL,[SI]
MOV [DI],AL
INC SI
INC DI
LOOP COPY_STEP
POP DI
POP SI
RET
COPY_MAP ENDP

SHUFFLE_MAP PROC
; in every row, the first 4 steps swap places with a random step ahead
PUSH SI
MOV SI,1                       ; first step of the first row
SHUFFLE_ROW:
MOV CX,4
SHUFFLE_NEXT:
PUSH CX                        ; ROLL_DICE changes CX
CALL ROLL_DICE
POP CX
MOV BL,DICE
MOV BH,0
ADD BX,SI                      ; BX = the other step, 1 to 6 steps ahead
CMP BL,FINISH                  ; the bunker cannot move
JE SHUFFLE_SKIP
MOV AL,BOARD[SI]
MOV AH,BOARD[BX]
MOV BOARD[SI],AH
MOV BOARD[BX],AL
SHUFFLE_SKIP:
INC SI
LOOP SHUFFLE_NEXT
ADD SI,6                       ; first step of the next row
MOV AX,SI
CMP AL,FINISH
JL SHUFFLE_ROW
POP SI
RET
SHUFFLE_MAP ENDP

GET_SYMBOL PROC
; Input: BX = step number   Output: DL = its symbol
PUSH BX
MOV DL,'E'
CMP BL,FINISH                  ; bunker or past it
JGE SYMBOL_END
MOV DL,'?'
CMP KNOWN[BX],0                ; nobody uncovered this step
JE SYMBOL_END
MOV BL,BOARD[BX]               ; BX = code of the step
MOV DL,SYMBOLS[BX]
SYMBOL_END:
POP BX
RET
GET_SYMBOL ENDP

USE_SCOUT PROC
; 10 coins: uncovers the next 6 steps on the map
CMP COINS[SI],10
JB SCOUT_POOR
MOV FOUND,0
MOV BL,POS[SI]
MOV BH,0
MOV CX,6
UNCOVER_NEXT:
INC BX
CMP BL,FINISH
JGE UNCOVER_SKIP
CMP KNOWN[BX],1                ; already uncovered
JE UNCOVER_SKIP
MOV KNOWN[BX],1
INC FOUND
CALL SHOW_STEP
UNCOVER_SKIP:
LOOP UNCOVER_NEXT
CMP FOUND,0                    ; nothing new, so do not take the coins
JE SCOUT_NOTHING
SUB COINS[SI],10
CALL SCOUT_VIEW
RET
SCOUT_POOR:
PRINT M_POOR
RET
SCOUT_NOTHING:
PRINT M_KNOWN
RET
USE_SCOUT ENDP

SCOUT_VIEW PROC
; shows what every dice number would land on
PUSH DI
LEA DI,SCOUT+9                 ; place of the first dot
MOV BL,POS[SI]
MOV BH,0
MOV CX,6
SCOUT_NEXT:
INC BX
CALL GET_SYMBOL
MOV [DI],DL                    ; change the dot to the symbol
ADD DI,5                       ; next dot
LOOP SCOUT_NEXT
POP DI
GOTO 19,0
PRINT SCOUT
RET
SCOUT_VIEW ENDP

SHOW_MAP PROC
; prints the hidden map, always 5 rows
GOTO 1,0
MOV CX,5
ROW_NEXT:
PRINT QROW
CMP FINISH,50
JE ROW_DONE
PRINT QROW                     ; 100 steps, so 20 in one row
ROW_DONE:
NEWLINE
LOOP ROW_NEXT
MOV BL,FINISH                  ; only the bunker is known
MOV BH,0
CALL SHOW_STEP
RET
SHOW_MAP ENDP

SHOW_STEP PROC
; Input: BX = step. Prints it in its place on the map.
; 1 and 2 are the soldiers, X = both
CMP BX,0                       ; the starting camp is not on the map
JE STEP_DONE
MOV AX,BX
DEC AX
DIV ROWLEN                     ; AL = row, AH = place in the row
MOV DH,AL
INC DH                         ; the map starts at row 1
MOV AL,3
MUL AH                         ; every step is 3 columns wide
MOV DL,AL
MOV AH,2
INT 10H                        ; BH is already 0
CALL GET_SYMBOL
CMP BL,POS[0]
JNE MAP_SECOND
MOV DL,'1'
CMP BL,POS[1]
JNE MAP_PRINT
MOV DL,'X'
JMP MAP_PRINT
MAP_SECOND:
CMP BL,POS[1]
JNE MAP_PRINT
MOV DL,'2'
MAP_PRINT:
MOV AH,2
INT 21H
STEP_DONE:
RET
SHOW_STEP ENDP

MOVE_SOLDIER PROC
; moves the soldier by DICE steps
MOV AL,DICE
CALL GO_FORWARD
MOV DH,21                      ; second line of the last move
CALL GOTO_RESULT
PRINT M_MOVED
PRINT_BYTE POS[SI]
RET
MOVE_SOLDIER ENDP

GO_FORWARD PROC
; Input: AL = steps. The soldier stops at the bunker.
ADD AL,POS[SI]
CMP AL,FINISH
JLE FORWARD_OK
MOV AL,FINISH
FORWARD_OK:
MOV POS[SI],AL
RET
GO_FORWARD ENDP

; =============== MEMBER 2 : features 4, 5, 6 ===============

GOTO_RESULT PROC
; Input: DH = row for player 1, player 2 is 2 rows lower
CMP SI,0
JE RESULT_ROW
ADD DH,2
RESULT_ROW:
MOV DL,0
MOV BH,0
MOV AH,2
INT 10H
RET
GOTO_RESULT ENDP

START_RESULT PROC
; clears the last move of this soldier, then prints the name and the dice
CMP SI,0
JNE RESULT_TWO
CLEAR 20,21
JMP RESULT_NAME
RESULT_TWO:
CLEAR 22,23
RESULT_NAME:
MOV BX,SI
CALL PRINT_NAME
PRINT M_WITH
PRINT_BYTE DICE
PRINT SPACES
RET
START_RESULT ENDP

STEP_EFFECT PROC
; does the effect of the step where the soldier is standing
MOV AX,0                       ; 0 marks the end of the steps kept in the stack
PUSH AX
CHECK_STEP:
MOV BL,POS[SI]
MOV BH,0
MOV KNOWN[BX],1                ; this step is not a secret anymore
CMP BL,FINISH
JE AT_BUNKER
MOV AL,BOARD[BX]
CMP AL,1
JE SMALL_MINE
CMP AL,2
JE HEAVY_MINE
CMP AL,3
JE GOT_SEAL
CMP AL,4
JE GOT_BONUS
CMP AL,5
JE GOT_CRATE
CMP AL,6
JE GOT_ZONE
JMP EFFECT_END                 ; empty step

; ---------- feature 4 : mines and lives ----------
SMALL_MINE:
PRINT M_SMINE
MOV CL,5                       ; CL = steps to go back
JMP MINE_HIT
HEAVY_MINE:
PRINT M_HMINE
MOV CL,10
MINE_HIT:
CMP SEAL[SI],0                 ; seal is checked first, then shield
JNE SEAL_HELPS
CMP SHIELD[SI],2
JE SHIELD_HELPS
DEC LIVES[SI]
PUSH BX                        ; the soldier leaves this step, print it later
MOV BX,SI
CALL GO_BACK
PRINT M_HURT
PRINT_BYTE POS[SI]
JMP EFFECT_END
SEAL_HELPS:
PRINT M_SEALD
JMP EFFECT_END
SHIELD_HELPS:
MOV SHIELD[SI],0               ; the shield works only once
PRINT M_SHLDD
JMP EFFECT_END

; ---------- feature 5 : protective seal ----------
GOT_SEAL:
MOV SEAL[SI],5                 ; 5 because this move is also counted below
PRINT M_GSEAL
JMP EFFECT_END

; ---------- feature 6 : bonus, crate, safe zone ----------
GOT_BONUS:
PUSH BX                        ; the soldier leaves this step, print it later
MOV AL,5
CALL GO_FORWARD
SAFE_JUMP:                     ; never land on a mine after a bonus
MOV BL,POS[SI]
CMP BOARD[BX],1
JE JUMP_MORE
CMP BOARD[BX],2
JNE JUMP_END
JUMP_MORE:
INC POS[SI]
JMP SAFE_JUMP
JUMP_END:
PRINT M_BONUS
PRINT_BYTE POS[SI]
JMP CHECK_STEP                 ; the new step can have an effect too
GOT_CRATE:
ADD COINS[SI],10
MOV BOARD[BX],0                ; the crate is taken, so the step is empty now
PRINT M_CRATE
JMP EFFECT_END
GOT_ZONE:
MOV SAFE[SI],BL                ; remember it as the last safe zone
PRINT M_ZONE
JMP EFFECT_END
AT_BUNKER:
PRINT M_BUNK

EFFECT_END:
CMP SEAL[SI],0                 ; one protected move is finished
JE NO_SEAL
DEC SEAL[SI]
NO_SEAL:
POP BX                         ; print the steps that the soldier left
CMP BX,0
JE LEFT_END
CALL SHOW_STEP
JMP NO_SEAL
LEFT_END:
RET
STEP_EFFECT ENDP

GO_BACK PROC
; Input: BX = soldier (0 or 1), CL = steps
; the soldier never goes back past the last safe zone
MOV AL,POS[BX]
SUB AL,CL
CMP AL,SAFE[BX]
JGE BACK_OK
MOV AL,SAFE[BX]
BACK_OK:
MOV POS[BX],AL
RET
GO_BACK ENDP

; =============== MEMBER 3 : features 7, 8, 9 ===============

PLAYER_MENU PROC
; the player can use coins and lifelines until Move or Dodge is chosen
CALL SHOW_DICE
GOTO 17,0
PRINT OPTIONS
ASK_ACTION:
GOTO 18,67                     ; after the word Choose
MOV AH,1
INT 21H
CMP AL,'1'
JE ACTION_END
PUSH AX                        ; keep the key
CLEAR 19,19                    ; the answer is printed in row 19
POP AX
CMP AL,'2'
JE CHOSE_ONE
CMP AL,'3'
JE CHOSE_TWO
CMP AL,'4'
JE CHOSE_REROLL
CMP AL,'5'
JE CHOSE_SHIELD
CMP AL,'6'
JE CHOSE_STRIKE
CMP AL,'7'
JE CHOSE_SCOUT
CMP AL,'8'
JE CHOSE_DODGE
PRINT M_BAD
JMP ASK_ACTION
CHOSE_ONE:
MOV CL,1
CALL USE_BOOST
JMP ACTION_SHOW
CHOSE_TWO:
MOV CL,2
CALL USE_BOOST
JMP ACTION_SHOW
CHOSE_REROLL:
CALL USE_REROLL
JMP ACTION_SHOW
CHOSE_SHIELD:
CALL USE_SHIELD
JMP ACTION_SHOW
CHOSE_SCOUT:
CALL USE_SCOUT
JMP ACTION_SHOW
CHOSE_DODGE:
CALL USE_DODGE
CMP DODGED[SI],1               ; the turn is over
JE ACTION_END
JMP ASK_ACTION
CHOSE_STRIKE:
CALL USE_AIRSTRIKE
ACTION_SHOW:                   ; show the new dice and the new values
CALL SHOW_DICE
MOV BX,SI
CALL SHOW_PANEL
JMP ASK_ACTION
ACTION_END:
CLEAR 16,19                    ; the menu is not needed anymore
RET
PLAYER_MENU ENDP

; ---------- feature 7 : coins and dice boost ----------

USE_BOOST PROC
; Input: CL = 1 or 2 extra steps, 10 coins for each step
CMP BOOSTED,1
JE BOOST_ONCE
MOV AL,10
MUL CL                         ; AL = price
CMP COINS[SI],AL
JB BOOST_POOR
SUB COINS[SI],AL
ADD DICE,CL
MOV BOOSTED,1
PRINT M_BOOST
PRINT_BYTE DICE
PRINT SPACES
RET
BOOST_ONCE:
PRINT M_ONCE
RET
BOOST_POOR:
PRINT M_POOR
RET
USE_BOOST ENDP

SHOW_DICE PROC
; shows the dice and the step where the soldier will land
CLEAR 16,16
PRINT M_DICE
PRINT_BYTE DICE
PRINT M_LAND
MOV BL,POS[SI]
ADD BL,DICE
MOV BH,0
CMP BL,FINISH
JLE DICE_OK
MOV BL,FINISH
DICE_OK:
MOV AX,BX
CALL PRINT_NUM
PRINT_CHAR ' '
CALL GET_SYMBOL
MOV AH,2
INT 21H
RET
SHOW_DICE ENDP

; ---------- feature 8 : airstrike and lifelines ----------

CHECK_COVER PROC
; Output: AL = 1 if the enemy is protected, 0 if not
MOV AL,1
CMP SEAL[DI],0
JNE COVER_END
CMP DODGED[DI],1               ; it dodged in the last turn
JE COVER_END
MOV BL,POS[DI]
MOV BH,0
CMP BOARD[BX],6                ; standing in a safe zone
JE COVER_END
MOV AL,0
COVER_END:
RET
CHECK_COVER ENDP

USE_AIRSTRIKE PROC
CMP COINS[SI],15
JB STRIKE_POOR
CALL CHECK_COVER
CMP AL,1
JE STRIKE_NO
SUB COINS[SI],15
MOV BL,POS[DI]
MOV BH,0
PUSH BX                        ; keep the old step of the enemy
MOV BX,DI                      ; the enemy goes back 5 steps
MOV CL,5
CALL GO_BACK
PRINT M_AIR
PRINT_BYTE POS[DI]
POP BX
CALL SHOW_STEP                 ; the enemy is not here anymore
MOV BL,POS[DI]
CALL SHOW_STEP                 ; the enemy is here now
MOV BX,DI
CALL SHOW_PANEL
RET
STRIKE_POOR:
PRINT M_POOR
RET
STRIKE_NO:
PRINT M_COVER
RET
USE_AIRSTRIKE ENDP

USE_REROLL PROC
CMP BOOSTED,1                  ; a boosted dice cannot be rolled again
JE REROLL_NO
CMP REROLL[SI],0
JE REROLL_USED
MOV REROLL[SI],0
CALL ROLL_DICE
PRINT M_REOK
PRINT_BYTE DICE
PRINT SPACES
RET
REROLL_NO:
PRINT M_ONCE
RET
REROLL_USED:
PRINT M_USED
RET
USE_REROLL ENDP

USE_SHIELD PROC
CMP SHIELD[SI],1
JNE SHIELD_USED
MOV SHIELD[SI],2
PRINT M_SHON
RET
SHIELD_USED:
PRINT M_USED
RET
USE_SHIELD ENDP

USE_DODGE PROC
; the soldier does not move in this turn. 2 are free, then 20 coins each
CMP DODGES[SI],0
JE BUY_DODGE
DEC DODGES[SI]
JMP DODGE_OK
BUY_DODGE:
CMP COINS[SI],20
JB DODGE_POOR
SUB COINS[SI],20
DODGE_OK:
MOV DODGED[SI],1
RET
DODGE_POOR:
PRINT M_POOR
RET
USE_DODGE ENDP

; ---------- feature 9 : rounds and scoreboard ----------

PLAY_MATCH PROC
; SI = soldier whose turn it is, DI = the other one (0 or 1)
MOV SI,0
MOV DI,1
MOV WINS[0],0
MOV WINS[1],0
MOV COINS[0],20
MOV COINS[1],20
MOV ROUND,1

NEW_ROUND:
CALL START_ROUND
NEW_TURN:
MOV BOOSTED,0
MOV FOUND,0
MOV DODGED[SI],0               ; an old dodge does not protect anymore
CALL SHOW_TURN
CMP MODE,2
JNE HUMAN
CMP SI,1                       ; in mode 2, soldier 1 is the computer
JNE HUMAN
CALL ROLL_DICE
CALL COMPUTER_SCOUT
CALL START_RESULT
CALL COMPUTER_TURN
JMP MOVE_NOW
HUMAN:
GOTO 16,0
PRINT M_ROLL
MOV AH,1
INT 21H
CALL ROLL_DICE
CALL PLAYER_MENU
CALL START_RESULT
MOVE_NOW:
CMP DODGED[SI],1
JE STAY_HERE
MOV BL,POS[SI]
MOV BH,0
PUSH BX                        ; keep the old step
CALL MOVE_SOLDIER
CALL STEP_EFFECT
POP BX
CALL SHOW_STEP                 ; the soldier is not here anymore
MOV BL,POS[SI]
CALL SHOW_STEP                 ; the soldier is here now
JMP TURN_END
STAY_HERE:
MOV DH,21
CALL GOTO_RESULT
PRINT M_DODGE
PRINT_BYTE POS[SI]
TURN_END:
MOV BX,SI
CALL SHOW_PANEL
CALL CHECK_ROUND
PUSH SI                        ; swap SI and DI, now the other soldier plays
PUSH DI
POP SI
POP DI
CMP WINNER,0
JE NEW_TURN

CALL END_ROUND
CMP WINS[0],2                  ; best of 3
JE MATCH_END
CMP WINS[1],2
JE MATCH_END
INC ROUND
CMP ROUND,3
JLE NEW_ROUND
MATCH_END:
CALL SHOW_CHAMPION
RET
PLAY_MATCH ENDP

START_ROUND PROC
; everything starts again except coins and wins
CLEAR 0,24
PRINT M_WAIT
CALL COPY_MAP
CALL SHUFFLE_MAP
MOV BX,0
HIDE_NEXT:                     ; hide the whole map again
MOV KNOWN[BX],0
INC BX
CMP BL,FINISH
JL HIDE_NEXT
MOV KNOWN[BX],1                ; everyone knows the bunker
MOV WINNER,0
MOV BX,0
RESET_NEXT:
MOV POS[BX],0
MOV SAFE[BX],0
MOV SEAL[BX],0
MOV LIVES[BX],3
MOV REROLL[BX],1
MOV SHIELD[BX],1
MOV DODGES[BX],2
MOV DODGED[BX],0
INC BX
CMP BX,2
JL RESET_NEXT
MOV TIMER,27                   ; 27 turns for 50 steps, 55 turns for 100 steps
CMP FINISH,50
JE TIMER_OK
MOV TIMER,55
TIMER_OK:
CALL SHOW_PAGE
RET
START_ROUND ENDP

SHOW_PAGE PROC
; draws the page of a round once, after that only the changed parts are printed
CLEAR 0,24
PRINT TITLE1
PRINT_BYTE FINISH
GOTO 0,6
PRINT_BYTE ROUND
CALL SHOW_MAP
GOTO 6,0
PRINT PANEL
MOV BX,0
PAGE_NEXT:
MOV DH,7                       ; the name is above the panel
MOV DL,2
CALL GOTO_PANEL
CALL PRINT_NAME
CALL SHOW_PANEL
INC BX
CMP BX,2
JL PAGE_NEXT
RET
SHOW_PAGE ENDP

SHOW_TURN PROC
; shows the timer and puts > before the soldier who is playing
GOTO 0,23
PRINT_BYTE TIMER
PRINT_CHAR ' '                 ; removes the old digit
MOV BX,SI
MOV DH,7
MOV DL,0
CALL GOTO_PANEL
PRINT_CHAR '>'
MOV BX,DI
MOV DH,7
MOV DL,0
CALL GOTO_PANEL
PRINT_CHAR ' '
RET
SHOW_TURN ENDP

SHOW_PANEL PROC
; Input: BX = soldier (0 or 1). Prints the new values of this soldier.
PANEL_NUM 8,POS[BX]
PANEL_NUM 9,LIVES[BX]
PANEL_NUM 10,COINS[BX]
PANEL_NUM 11,SEAL[BX]
MOV DH,12
MOV DL,12
CALL GOTO_PANEL
MOV AL,SHIELD[BX]
CALL PRINT_STATE
MOV DH,13
MOV DL,12
CALL GOTO_PANEL
MOV AL,REROLL[BX]
CALL PRINT_STATE
PANEL_NUM 14,DODGES[BX]
RET
SHOW_PANEL ENDP

GOTO_PANEL PROC
; Input: DH = row, DL = column for player 1, BX = soldier
CMP BX,0
JE PANEL_LEFT
ADD DL,28                      ; the panel of player 2 is 28 columns to the right
PANEL_LEFT:
MOV AH,2
INT 10H                        ; BH is already 0
RET
GOTO_PANEL ENDP

PRINT_STATE PROC
; Input: AL = 0, 1 or 2   prints used, ready or ON
MOV CL,6
MUL CL                         ; every word is 6 bytes
LEA DX,STATE
ADD DX,AX
MOV AH,9
INT 21H
RET
PRINT_STATE ENDP

PRINT_NAME PROC
; Input: BX = soldier (0 or 1)
MOV AL,11
MUL BL                         ; every name is 11 bytes
LEA DX,NAMES
ADD DX,AX
MOV AH,9
INT 21H
RET
PRINT_NAME ENDP

END_ROUND PROC
; gives the coins and the win, then shows the scoreboard
GOTO 17,0
PRINT M_OVER                   ; time to see the last move
MOV AH,1
INT 21H
MOV BX,0
LIFE_COINS:                    ; 5 coins for every life left
MOV AL,5
MUL LIVES[BX]
ADD COINS[BX],AL
INC BX
CMP BX,2
JL LIFE_COINS

CLEAR 0,24
PRINT M_BOARD
CMP WINNER,3
JE ROUND_DRAW
MOV BL,WINNER
MOV BH,0
DEC BX                         ; winner 1 is index 0, winner 2 is index 1
INC WINS[BX]
ADD COINS[BX],20
CALL PRINT_NAME
JMP SCOREBOARD
ROUND_DRAW:
PRINT M_DRAW

SCOREBOARD:
NEWLINE
NEWLINE
MOV BX,0
SCORE_NEXT:
CALL PRINT_NAME
PRINT M_WINS
PRINT_BYTE WINS[BX]
PRINT M_LIVES
PRINT_BYTE LIVES[BX]
PRINT M_COINS
PRINT_BYTE COINS[BX]
NEWLINE
INC BX
CMP BX,2
JL SCORE_NEXT
PRINT ANYKEY
MOV AH,1
INT 21H
RET
END_ROUND ENDP

SHOW_CHAMPION PROC
; most wins, and if wins are equal then most coins
CLEAR 0,24
PRINT M_CHAMP
MOV BX,0
MOV AL,WINS[0]
CMP AL,WINS[1]
JA CHAMP_NAME
JB CHAMP_TWO
MOV AL,COINS[0]
CMP AL,COINS[1]
JA CHAMP_NAME
JB CHAMP_TWO
PRINT M_DRAW
JMP CHAMP_END
CHAMP_TWO:
MOV BX,1
CHAMP_NAME:
CALL PRINT_NAME
CHAMP_END:
NEWLINE
PRINT ANYKEY
MOV AH,1
INT 21H
RET
SHOW_CHAMPION ENDP

; ---------- used by everyone ----------

CLEAR_ROWS PROC
; Input: CH = first row, DH = last row. The cursor goes to the first row.
PUSH BX
MOV AX,0600H                   ; AH = 6 scroll up, AL = 0 clears everything
MOV BH,7                       ; white on black
MOV CL,0                       ; from column 0
MOV DL,79                      ; to column 79
INT 10H
MOV DH,CH
MOV DL,0
MOV BH,0
MOV AH,2
INT 10H
POP BX
RET
CLEAR_ROWS ENDP

PRINT_NUM PROC
; prints the number in AX, keeps every register
PUSH AX
PUSH BX
PUSH CX
PUSH DX
MOV BX,10
MOV CX,0                       ; CX = number of digits
NUM_DIVIDE:
MOV DX,0
DIV BX                         ; DX = last digit
PUSH DX                        ; keep it, the last digit comes out first
INC CX
CMP AX,0
JNE NUM_DIVIDE
NUM_PRINT:
POP DX
ADD DL,30H
MOV AH,2
INT 21H
LOOP NUM_PRINT
POP DX
POP CX
POP BX
POP AX
RET
PRINT_NUM ENDP

END MAIN
