
;***********************************************************
;*
;*	This is the TRANSMIT skeleton file for Lab 7 of ECE 375
;*
;*  	Rock Paper Scissors
;* 	Requirement:
;* 	1. USART1 communication
;* 	2. Timer/counter1 Normal mode to create a 1.5-sec delay
;***********************************************************
;
;*	 Author: Ai'dan Iv and Kevin Ng
;*	   Date: Fall 2022
;*
;***********************************************************

.include "m32U4def.inc"         ; Include definition file

;***********************************************************
;*  Internal Register Definitions and Constants
;***********************************************************
.def    mpr = r16               ; Multi-Purpose Register
.def	string_counter = r17	; register used for print function, holds # of chars
.def	state = r18				; Used to control program flow
.def	their_gesture = r19		; This is what is updated be Rx
.def	our_gesture = r23		; This is our gesture, and is transmitted by Tx
.def    mpr1 = r24				; Extra multi-purpose register

; Use this signal code between two boards for their game ready
.equ    SendReady = 0b11111111

;***********************************************************
;*  Start of Code Segment
;***********************************************************
.cseg                           ; Beginning of code segment

;***********************************************************
;*  Interrupt Vectors
;***********************************************************
.org    $0000                   ; Beginning of IVs
	    rjmp    INIT            	; Reset interrupt

.org	$0002
		rcall Increment_State	;Will change state to waiting from welcome screen
		reti

.org	$0004
		rcall Select_Gesture
		reti ;Choose the gesture 

.org	$003C
		rcall USART_Receive
		reti

.org    $0056                   ; End of Interrupt Vectors

;***********************************************************
;*  Program Initialization
;***********************************************************
INIT:
	;Stack Pointer (VERY IMPORTANT!!!!)
	;I/O Ports
	; Initialize the Stack Pointer (VERY IMPORTANT!!!!)
        ldi        mpr, low(RAMEND)
        out        SPL, mpr        ; Load SPL with low byte of RAMEND
        ldi        mpr, high(RAMEND)
        out        SPH, mpr        ; Load SPH with high byte of RAMEND

    ; Initialize Port B for output
        ldi        mpr, $F0        ; Set Port B Data Direction Register
        out        DDRB, mpr        ; for output
        ldi        mpr, $00        ; Initialize Port B Data Register
        out        PORTB, mpr        ; so all Port B outputs are low

    ; Initialize Port D for input
        ldi        mpr, $00        ; Set Port D Data Direction Register
        out        DDRD, mpr        ; for input
        ldi        mpr, $FF        ; Initialize Port D Data Register
        out        PORTD, mpr        ; so all Port D inputs are Tri-State

	; Configure External Interrupts, if needed
        ldi mpr, (1<<ISC01)|(0<<ISC00)|(1<<ISC11)|(0<<ISC10)
        sts EICRA, mpr ; Use sts, EICRA is in extended I/O space
        ; Configure the External Interrupt Mask
        ldi mpr, (1<<INT0)|(1<<INT1)
        out EIMSK, mpr
        ; Turn on interrupts
		


	;USART1
	;Set baudrate at 2400bps
	;Enable receiver and transmitter
	;Set frame format: 8 data bits, 2 stop bits

	ldi        mpr, $02
	sts        UCSR1A, mpr ; set double speed
	ldi        mpr, 0b10011000 
	sts        UCSR1B, mpr ;enable receive and transmitter, RX complete interrupt enable, char size
	ldi        mpr, 0b00_00_1_11_0 ;asyncronous, char size, parity disabled, 2 stop bit, char size, clock pol
	sts        UCSR1C, mpr

	;;double speed mode 
	Ldi mpr, $03
	Sts UBRR1H, mpr
	Ldi mpr, $40
	Sts UBRR1L, mpr

	;TIMER/COUNTER1 + TIMER/COUNTER0
	;Set Normal mode
	ldi mpr, 0b00000000
	sts TCCR1A, mpr
	out TCCR0A, mpr
	ldi mpr, (0 << WGM13)|(0 << WGM12)|(1<<CS12)|(0<<CS11)|1 ;prescale value 1024
	sts TCCR1B, mpr
	out TCCR0B, mpr


	;Other
		ldi state, $00	;initialize state to beginning 
		ldi our_gesture, $00	;initialize gesture to nothing
		rcall LCDInit	;Initialize LCD
		sei	;Set interrupts
;***********************************************************
;*  Main Program
;***********************************************************
MAIN:
		;print welcome message
		rcall Welcome_Function

		;wait for PD7 to be pressed to change program state
CHECKPOINT1: cpi state, $01
		brne CHECKPOINT1
		;print waiting state and transmit ready signal
		rcall Waiting_State
		
		;Wait for ready signal to be received from other board
WAIT: 
		cpi their_gesture, SendReady
		brne WAIT
		;will clear LDC when it receives signal from partner 
		rcall LCDCLr

		;Display game start message on line1,
		ldi Zh, high(Game_Start_START<<1)
		ldi Zl, low(Game_Start_START<<1)
		ldi string_counter, 10
		rcall Print_Line1
		

		;Delay 6 seconds, this state will allow gesture to be selected 
		ldi state, $02 ;state $02 is only state where gestures may be selected using interrupt 1
		rcall DELAY_6_SECONDS
		ldi state, $03	;lock gesture (aka no more change allowed)
		mov mpr, our_gesture	;move our_gesture to mpr for trasmit function
		rcall USART_Transmit	;send our_gesture to other board

WAIT2:	cpi their_gesture, Sendready	;wait routine for boards, will wait till it receives a gesture
		breq WAIT2

		rcall Display_Opponent	;Will display received gesture
		rcall DELAY_6_SECONDS	;Delay
		
		rcall Imagine_Losing	;Will display result based on received gesture
		rcall DELAY_6_SECONDS	;Delay
		ldi state, $00	;Reset game state
		ldi our_gesture, $10	;Reset gesture 

		
		rjmp	MAIN ;Game restart

;***********************************************************
;*	Functions and Subroutines
;***********************************************************
;-----------------------------------------------------------
; Func: Increment_State (Interrupt 0 for PD7)
; Desc: Changes game state by loading state to $01 if state
; is currently $00
;-----------------------------------------------------------
Increment_State:
	cpi state, $00	;Will only change state to $01 if game state is current $00
	brne exit_increment_state
	ldi state, $01

exit_increment_state:
	rcall Debouncer_Delay
	ldi mpr, 0b0000_0011
	out EIFR, mpr
	ret

;-----------------------------------------------------------
; Func: Welcome Function
; Desc: Prints Welcome please press PD7
;-----------------------------------------------------------

Welcome_Function:
	rcall LCDClr
	ldi Zh, high(STRING_START<<1)
	ldi Zl, low(STRING_START<<1)
	ldi string_counter, 8
	rcall Print_Line1

	ldi Zh, high(Press_PD7_START<<1)
	ldi Zl, low(Press_PD7_START<<1)
	ldi string_counter, 16
	rcall Print_Line2
	ret

;-----------------------------------------------------------
; Func: Waiting State State
; Desc: Print ready waiting message. This function also 
; transmits the a ready signal to the other board before returning
;-----------------------------------------------------------
Waiting_State:
	rcall LCDCLr
	ldi state, $01
	ldi Zh, high(Ready_Waiting_START<<1)
	ldi Zl, low(Ready_Waiting_START<<1)
	ldi string_counter, 14
	rcall Print_Line1

	ldi Zh, high(For_Opponent_START<<1)
	ldi Zl, low(For_Opponent_START<<1)
	ldi string_counter, 16
	rcall Print_Line2

	;send out ready signal
	ldi mpr, SendReady
	rcall USART_Transmit ;transmit mpr 
	ret

;-----------------------------------------------------------
; Func: USART_Transmit
; Desc: Checks if the transmit buffer is empty (ready for 
; next transmition), if it is then it will store the value
; of mpr in UDR1 for transmission 
;-----------------------------------------------------------
USART_Transmit:
	push mpr1
	lds mpr1, UCSR1A ;using mpr1 to store UCSR1A
	sbrs mpr1, UDRE1 ;skip only when UDRE1 is set 
	rjmp USART_Transmit
	sts UDR1, mpr
	pop mpr1
	ret

;-----------------------------------------------------------
; Func: Receiving Data 
; Desc: USART1 Receive function, called when interrupt is triggered 
;-----------------------------------------------------------
USART_Receive:
	lds their_gesture, UDR1	;update on receive complete interrupt
	ret

;-----------------------------------------------------------
; Func: Print Line 1
; Desc: Moves our strings from program memory to data memory
; specifically for line 1, uses string_counter for loop
;-----------------------------------------------------------

Print_Line1:
	ldi Yh, 0x01 ;initialize Y word to point at beginning of line 1 for display
	ldi Yl, 0x00
	Ploop1:
	lpm mpr, Z+ ;load first letter of string and increment to point to next letter
	st Y+, mpr ;increment Y to point at next address
	dec string_counter
	brne Ploop1 ;If branch is equal we've reached the end of the first string
	rcall LCDBackLightOn
	rcall LCDWrLn1
	ret

;-----------------------------------------------------------
; Func: Print Line 2
; Desc: Moves our strings from program memory to data memory
; specifically for line 2, uses string_counter for loop
;-----------------------------------------------------------
Print_Line2:
	ldi Yh, 0x01 ;initialize Y word to point at beginning of line 2 for display
	ldi Yl, 0x10
	Ploop2:
	lpm mpr, Z+ ;load first letter of string and increment to point to next letter
	st Y+, mpr ;increment Y to point at next address
	dec string_counter
	brne Ploop2 ;If branch is equal we've reached the end of the first string
	rcall LCDWrLn2
	ret

;-----------------------------------------------------------
; Func: Imagine_Losing 
; Desc: This function displays game result using
; their_gesture and our_gesture. Mainly relies on exclusive
; or. The result of eor as well as our_gesture determines
; what message is printed out to the user
;-----------------------------------------------------------
Imagine_Losing:
	rcall LCDCLrLn1
	eor their_gesture, our_gesture
	;handle scissors
	cpi our_gesture, 0b10
	brne ROCK
	
	cpi their_gesture, 0b01 ;win for scissors
	brne scissor_lose
	ldi Zh, high(Won_START<<1)
	ldi Zl, low(Won_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

scissor_lose: cpi their_gesture, 0b11 ; lose for scissors
	brne scissor_draw
	ldi Zh, high(Lost_START<<1)
	ldi Zl, low(Lost_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

scissor_draw: cpi their_gesture, 0b00	;draw for scissors 
	ldi Zh, high(Draw_START<<1)
	ldi Zl, low(Draw_START<<1)
	ldi string_counter, 4
	rcall Print_Line1
	rjmp EXIT

ROCK: cpi our_gesture, 0b01
	brne PAPER
	cpi their_gesture, 0b11	;win for rock
	brne rock_lose
	ldi Zh, high(Won_START<<1)	
	ldi Zl, low(Won_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

rock_lose: cpi their_gesture, 0b10 ;lose for rock
	brne rock_draw
	ldi Zh, high(Lost_START<<1)
	ldi Zl, low(Lost_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

rock_draw:	cpi their_gesture, 0b00	;draw for rock
	ldi Zh, high(Draw_START<<1)
	ldi Zl, low(Draw_START<<1)
	ldi string_counter, 4
	rcall Print_Line1
	rjmp EXIT

PAPER: 
	cpi their_gesture, 0b10	;win for paper
	brne paper_lose
	ldi Zh, high(Won_START<<1)
	ldi Zl, low(Won_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

paper_lose: cpi their_gesture, 0b01	;lose for paper
	brne paper_draw
	ldi Zh, high(Lost_START<<1)
	ldi Zl, low(Lost_START<<1)
	ldi string_counter, 8
	rcall Print_Line1
	rjmp EXIT

paper_draw: cpi their_gesture, 0b00	;draw for paper
	ldi Zh, high(Draw_START<<1)
	ldi Zl, low(Draw_START<<1)
	ldi string_counter, 4
	rcall Print_Line1
	rjmp EXIT

EXIT:
	ret 


;-----------------------------------------------------------
; Func: Select Gesture (Interrupt 1 function)
; Desc: Select and prints out current gesture to user. Will cycle
; from rock -> paper -> scissor based on current value of
; our_gesture. Will also update the LCD with current selection.
; this function will only update selected gesture if state is $02
;-----------------------------------------------------------
Select_Gesture:
	cpi state, $02	;check if in right game state
	brne Select_Gesture_Exit

	rcall LCDClrLn2	;clear line 2 before updating 
	; if default value, initialize to rock and update our_gesture value
	cpi our_gesture, $00	
	brne Select_Gesture_Rock
	ldi our_gesture, 0b01
	ldi Zh, high(Rock_START<<1)
	ldi Zl, low(Rock_START<<1)
	ldi string_counter, 4
	rcall Print_Line2
	rjmp Select_Gesture_Exit

	;if currently rock, update our_gesture value to paper and print paper
Select_Gesture_Rock:
	cpi our_gesture, 0b01
	brne Select_Gesture_Paper
	ldi our_gesture, 0b11

	ldi Zh, high(Paper_START<<1)
	ldi Zl, low(Paper_START<<1)
	ldi string_counter, 5
	rcall Print_Line2
	rjmp Select_Gesture_Exit

	;if currently paper, update our_gesture value to scissor and print scissor
Select_Gesture_Paper:
	cpi our_gesture, 0b11
	brne Select_Gesture_Scissor
	ldi our_gesture, 0b10

	ldi Zh, high(Scissor_START<<1)
	ldi Zl, low(Scissor_START<<1)
	ldi string_counter, 7
	rcall Print_Line2
	rjmp Select_Gesture_Exit

	;if currently scissor, update our_gesture value to rock and print rock
Select_Gesture_Scissor:
	ldi our_gesture, 0b01
	ldi Zh, high(Rock_START<<1)
	ldi Zl, low(Rock_START<<1)
	ldi string_counter, 4
	rcall Print_Line2
	rjmp Select_Gesture_Exit

Select_Gesture_Exit:
	rcall Debouncer_Delay
	ldi mpr, 0b0000_0011
	out EIFR, mpr
	
	ret

;-----------------------------------------------------------
; Func: Delay 6 Seconds
; Desc: This is our countdown function, updates LEDs based on 
; countdown state. Relies on DELAY_DEFAULT will waits for 1.5 secs
;-----------------------------------------------------------
DELAY_6_SECONDS:
	push mpr
	push mpr1
	
	;output 4 leds on before delaying (also make sure to not overwrite LCD leds)
	in mpr1, PORTB
	andi mpr1, 0b0000_1111
	ldi mpr, 0b1111_0000
	or mpr, mpr1
	out PORTB, mpr
	
	rcall DELAY_DEFAULT

	;output 3 leds on before delaying
	in mpr1, PORTB
	andi mpr1, 0b0000_1111
	ldi mpr, 0b0111_0000
	or mpr, mpr1
	out PORTB, mpr

	rcall DELAY_DEFAULT

	;output 2 leds on before delaying
	in mpr1, PORTB
	andi mpr1, 0b0000_1111
	ldi mpr, 0b0011_0000
	or mpr, mpr1
	out PORTB, mpr

	rcall DELAY_DEFAULT

	;output 1 led on before delaying
	in mpr1, PORTB
	andi mpr1, 0b0000_1111
	ldi mpr, 0b0001_0000
	or mpr, mpr1
	out PORTB, mpr

	rcall DELAY_DEFAULT
	
	;output 0 leds before returning from subroutine
	in mpr1, PORTB
	andi mpr1, 0b0000_1111
	ldi mpr, 0b0000_0000
	or mpr, mpr1
	out PORTB, mpr
	
	pop mpr1
	pop mpr
	ret

;-----------------------------------------------------------
; Func: Display Opponent function
; Desc: Displays opponents move based on received gesture.
; Will display opponents gesture on line1
;-----------------------------------------------------------
Display_Opponent:
	rcall LCDClrLn1

	;Check if received gesture is scissor
	cpi their_gesture, 0b10
	brne Display_Opponent_Rock
	ldi Zh, high(Scissor_START<<1)
	ldi Zl, low(Scissor_START<<1)
	ldi string_counter, 7
	rcall Print_Line1
	rjmp Display_Opponent_Exit

	;Check if received gesture is rock
Display_Opponent_Rock:
	cpi their_gesture, 0b01
	brne Display_Opponent_Paper
	ldi Zh, high(Rock_START<<1)
	ldi Zl, low(Rock_START<<1)
	ldi string_counter, 4
	rcall Print_Line1
	rjmp Display_Opponent_Exit
	
	;Check if received gesture is scissor
Display_Opponent_Paper:
	cpi their_gesture, 0b11
	brne Display_Opponent_Exit
	ldi Zh, high(Paper_START<<1)
	ldi Zl, low(Paper_START<<1)
	ldi string_counter, 5
	rcall Print_Line1
	rjmp Display_Opponent_Exit

Display_Opponent_Exit:
	ret
;-----------------------------------------------------------
; Func: Delay Default
; Desc: Will wait for approximately 1.5 seconds with each call
;-----------------------------------------------------------
DELAY_DEFAULT:
	push mpr 

	;load TCNT value with proper value for 1.5 sec delay
	LDI	mpr, high(53817)
	STS TCNT1H, mpr
	LDI mpr, low(53817)
	STS TCNT1L, mpr

	;Poll for overflow before returning
CHECK:
	IN	mpr, TIFR1
	ANDI mpr, 0b0000_0001
	BREQ CHECK
	LDI mpr, 0b0000_00001
	OUT TIFR1, mpr

	pop mpr
	ret

;-----------------------------------------------------------
; Func: Debouncer_Delay
; Desc: Will wait about 150 msec using Timer/Counter0.
; Used for debouncing delay.
;-----------------------------------------------------------
Debouncer_Delay:
	LDI mpr1, 15
Debouncer_Delay_10msec:
	LDI	mpr, 178
	OUT TCNT0, mpr
CHECK_Debouncer:
	IN	mpr, TIFR0
	ANDI mpr, 0b0000_0001
	BREQ CHECK_Debouncer
	LDI mpr, 0b0000_00001
	OUT TIFR0, mpr
	dec mpr1
	brne Debouncer_Delay_10msec
	ret

;***********************************************************
;*	Stored Program Data
;***********************************************************
;-----------------------------------------------------------
; An example of storing a string. Note the labels before and
; after the .DB directive; these can help to access the data
;-----------------------------------------------------------
STRING_START:
    .DB		"Welcome!"		; Declaring data in ProgMem
STRING_END:

Press_PD7_START:
	.DB		"Please press PD7"
Press_PD7_END:

Ready_Waiting_START:
	.DB		"Ready. Waiting"
Ready_Waiting_END:

For_Opponent_START:
	.DB		"for the opponent"
For_Opponent_END:

Game_Start_START:
	.DB		"Game start"
Game_Start_END:

Rock_START:
	.DB		"Rock"
Rock_END:

Scissor_START:
	.DB		"Scissor"
Scissor_END:

Paper_START:
	.DB		"Paper"
Paper_END:

Lost_START:
	.DB		"You Lost"
Lost_END:

Won_START:
	.DB		"You won!"
Won_END:

Draw_START:
	.DB		"Draw"
Draw_END:

;***********************************************************
;*	Additional Program Includes
;***********************************************************
.include "LCDDriver.asm"		; Include the LCD Driver

