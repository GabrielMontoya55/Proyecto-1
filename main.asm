/*
* NombreProgra.asm
*
* Creado: 2/03/2026
* Autor : Diego Gabriel Montoya Wilhelm
* Descripción: Proyecto 1, reloj
*/
/****************************************/
// Encabezado (Definición de Registros, Variables y Constantes)
.include "M328PDEF.inc"     // Include definitions specific to ATMega328P
.def temp = r16
.def cont_botones = r17    ;Para los LEDs (D9-D12)
.def contUNI_H = r19      ;UNIDADES HORAS
.def contDEC_H = r20    ;DECENAS HORAS  
.def contUNI_M = r21	;UNIDADES MINUTOS
.def contDEC_M = r25   ;DECENAS MINUTOS
.def patron_hex = r23
.def cuenta_ms = r24 


.org 0x0000
    rjmp setup

.org 0x0008                ;Interrupción de botones (PCINT1)
    rjmp ISR_PCINT1

.org 0x0020                ;Interrupción de Timer0 (Overflow)
    rjmp ISR_TMR0

	;Tabla para display de 7 segmentos (0-9)
TABLA:
.db 0x7B, 0x18, 0x75, 0x3D, 0x1E, 0x2F, 0x6F, 0x19, 0x7F, 0x1F

 /****************************************/
// Configuración de la pila
LDI     R16, LOW(RAMEND)
OUT     SPL, R16
LDI     R16, HIGH(RAMEND)
OUT     SPH, R16
/****************************************/
// Configuracion MCU
SETUP:
	ldi temp, 0
    sts UCSR0B, temp 

	ser temp            
    out DDRD, temp      

    ldi temp, 0x1E      
    out DDRB, temp

	ldi temp, (1 << PCIE1) 
    sts PCICR, temp
    ldi temp, (1 << PCINT8) | (1 << PCINT9) 
    sts PCMSK1, temp


    ldi temp, (1 << CS02) | (1 << CS00) ;Prescaler 1024
    out TCCR0B, temp
    ldi temp, (1 << TOIE0)              
    sts TIMSK0, temp

	clr contUNI_M
    clr contDEC_M
    clr contUNI_H
	clr contDEC_H
    clr cuenta_ms
    sei
    
/****************************************/
// Loop Infinito
MAIN_LOOP:

    sbi PORTB, 2          ;Activa unidades minutos
    cbi PORTB, 4           ;Desactiva decenas minutos
	cbi PORTB, 3		;Desactiva unidades horas
	cbi PORTB, 5		;Desactiva decenas horas
    
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, contUNI_M
    clr temp
    adc ZH, temp
    lpm patron_hex, Z         
    out PORTD, patron_hex  

    rcall delay_mux        ;pausa para visualizar el numero

    cbi PORTB, 2          ;Desactiva unidades minutos
    sbi PORTB, 4           ;Activa decenas minutos
	cbi PORTB, 3		;Desactiva unidades horas
	cbi PORTB, 5		;Desactiva decenas horas
    
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)

    add ZL, contDEC_M
    clr temp
    adc ZH, temp
    lpm patron_hex, Z         
    out PORTD, patron_hex  
	rcall delay_mux

	cbi PORTB, 2          ;Desactiva unidades minutos
    cbi PORTB, 4           ;Activa decenas minutos
	sbi PORTB, 3		;Desactiva unidades horas
	cbi PORTB, 5		;Desactiva decenas horas
    
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)

    add ZL, contUNI_H
    clr temp
    adc ZH, temp
    lpm patron_hex, Z         
    out PORTD, patron_hex  
	rcall delay_mux


	cbi PORTB, 2          ;Desactiva unidades minutos
    cbi PORTB, 4           ;Activa decenas minutos
	cbi PORTB, 3		;Desactiva unidades horas
	sbi PORTB, 5		;Desactiva decenas horas
    
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)

    add ZL, contDEC_H
    clr temp
    adc ZH, temp
    lpm patron_hex, Z         
    out PORTD, patron_hex  
	rcall delay_mux
      
    RJMP    MAIN_LOOP



delay_mux:
    ldi r22, 255
d1: dec r22
    brne d1
    ret
/****************************************/
// NON-Interrupt subroutines

/****************************************/
// Interrupt routines
ISR_PCINT1: 
    reti                

ISR_TMR0:
    inc cuenta_ms
    cpi cuenta_ms, 1    
    brne fin_tmr
    
    clr cuenta_ms
    inc contUNI_M          
    
    cpi contUNI_M, 10
    brne fin_tmr
    clr contUNI_M           ;reinicia display al llegar a 10
    inc contDEC_M         ;Incrementa decenas

    cpi contDEC_M, 6      ;Reset a los 60 segundos
    brne fin_tmr
    clr contDEC_M
    clr contUNI_M
	inc contUNI_H

	cpi contUNI_H, 10
	brne jaja
	clr contUNI_H
	inc contDEC_H

jaja:
    cpi contDEC_H, 2        ;¿Decenas de hora en 2?
    brne fin_tmr
    cpi contUNI_H, 4        ;¿Unidades de hora en 4?
    brne fin_tmr
    clr contDEC_M
    clr contUNI_M
    clr contDEC_H
    clr contUNI_H

fin_tmr:
    reti
/****************************************/
