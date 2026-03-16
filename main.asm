/*
* reloj.asm
*
* Creado: 2/03/2026
* Autor : Diego Gabriel Montoya Wilhelm
* Descripción: Proyecto 1
*/

/****************************************/

;FORMATE DE HORA ? HH:MM
;FORMATO DE FEHCA ? MM:DD
; Definicion de registros
.include "M328PDEF.inc"

.def temp       = r16
.def temp2      = r17
.def contUNI_H  = r18   ;UNIDADES HORAS
.def contDEC_H  = r19   ;DECENAS HORAS
.def contUNI_M  = r20   ;UNIDADES MINUTOS
.def contDEC_M  = r21   ;DECENAS MINUTOS
.def patron_hex = r23   
.def modo       = r25   ;GUARDAR MODO ACTUAL
;modos
;0 ? hora, 1 ? configurar hora, 2 ?  fecha, 3 ? configurar fecha, 4 ? configurar alarma		

; Variables en SRAM
.dseg
;UN BYTE DE MEMORIA PARA CADA VARIABLE EN SRAM
alarma_UNI_M:   .byte 1   ;UNIDADES DE MINUTO
alarma_DEC_M:   .byte 1   ;DECENAS DE MINUTO
alarma_UNI_H:   .byte 1   ;UNIDADES DE HORA
alarma_DEC_H:   .byte 1   ;DECENAS DE HORA

dia_UNI:        .byte 1   ;Unidades dia
dia_DEC:        .byte 1   ;Decenas dia
mes_UNI:        .byte 1   ;Unidades mes
mes_DEC:        .byte 1   ;Decenas mes
tick_500ms:     .byte 1   ;Contador para parpadeo 500ms 
alarma_activa:  .byte 1   ;1 = alarma sonando
overflow_cnt:   .byte 1   ;Contador overflows Timer0 para 500ms
estado_ant_C:   .byte 1   ;Estado anterior de PINC 
cont_segundos:  .byte 1   ;Contador de segundos 

.cseg

/****************************************/
;interrupciones
.org 0x0000
    rjmp SETUP

.org 0x0008                ;PCINT1 - botones A0-A4
    rjmp ISR_PCINT1

.org 0x001A                ;Timer1 Compare Match cada 60 segundos
    rjmp ISR_TMR1

.org 0x0020                ;Timer0 Overflow 
    rjmp ISR_TMR0

/****************************************/
;tabla de numeros de 0 a 9 de izquierda a derecha
TABLA:
.db 0x7B, 0x18, 0x75, 0x3D, 0x1E, 0x2F, 0x6F, 0x19, 0x7F, 0x1F

; Dias maximos por mes 
DIAS_MES:
.db 0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31, 0, 0, 0

/****************************************/
SETUP:
    ;Stack pointer
    ldi temp, LOW(RAMEND)
    out SPL, temp
    ldi temp, HIGH(RAMEND)
    out SPH, temp

    ;habilitar RX0 y TX1 como PD0 y PD1
    ldi temp, 0
    sts UCSR0B, temp

    ;Todos los pines son salidas en PORTD
	;PD0 hasta PD6 son los segmentos del display 7 segmentos PD7 es el buzzer de la alarma
    ser temp
    out DDRD, temp
    clr temp
    out PORTD, temp

    ;PORTB: PB0-PB5 como salidas 
	;PB0 led de HORA
	;PB1 led de fecha
	;PB2 transistor unidades minuto
	;PB3 transistor unidades hora
	;PB4 transistor decenas minuto
	;PB5 transistor decenas hora
    ldi temp, 0b00111111
    out DDRB, temp
    clr temp
    out PORTB, temp

    ;PORTC
	;PC0 - PC4 son pullups PC5 es una salida que controla las leds del centro

	;PC0 boton de aumento de decenas de horas display
	;PC1 boton de aumento de unidades de horas display
	;PC2 boton de aumento de decenas de horas display
	;PC3 boton de aumento de unidades de horas display
	;PC4 boton de cambio de modo, también desactiva la alarma
    ldi temp, (1 << PC5)
    out DDRC, temp
    ldi temp, 0b00011111   ; pull-ups en PC0-PC4
    out PORTC, temp

    in temp, PINC
    sts estado_ant_C, temp

    ;PCINT1: 
	;interrupciones en PC0-PC4
    ldi temp, (1 << PCIE1)
    sts PCICR, temp
    ldi temp, (1 << PCINT8)|(1 << PCINT9)|(1 << PCINT10)|(1 << PCINT11)|(1 << PCINT12)
    sts PCMSK1, temp

    ;Timer0: prescaler 1024, overflow interrupt (para parpadeo ~500ms)
	;CS02=1, CS01=0, CS00=1 ? prescaler 1024
    ;16MHz / 1024 = 15625 Hz ? overflow cada 256 = ~61 overflows/segundo
    ldi temp, (1 << CS02)|(1 << CS00)
    out TCCR0B, temp
    ldi temp, (1 << TOIE0)
    sts TIMSK0, temp

    ;Timer1: 
    ;16MHz / 1024 = 15625 Hz -> OCR1A = 15624 
    ;el timer cuenta hasta OCR1A, modo CTC
    ldi temp, (1 << WGM12)|(1 << CS12)|(1 << CS10)
    sts TCCR1B, temp
    ldi temp, HIGH(15624)
    sts OCR1AH, temp
    ldi temp, LOW(15624)
    sts OCR1AL, temp
    ldi temp, (1 << OCIE1A)
    sts TIMSK1, temp

    ;iniciar todos los contadores de tiempo en 0 
    clr contUNI_M
    clr contDEC_M
    clr contUNI_H
    clr contDEC_H
    clr modo

    ;Inicializar variables en SRAM todas en 0 por si acaso
    ldi temp, 0
    sts alarma_UNI_M, temp
    sts alarma_DEC_M, temp
    sts alarma_UNI_H, temp
    sts alarma_DEC_H, temp
    sts alarma_activa, temp
    sts tick_500ms, temp
    sts overflow_cnt, temp
    sts cont_segundos, temp

    ;Fecha inicial: 01/01
	;La fecha se inicia en el 1 de enero, 
	;la fehca se muestra como MM:DD
	;MES:DIA
    ldi temp, 1
    sts dia_UNI, temp
    ldi temp, 0
    sts dia_DEC, temp
    ldi temp, 1
    sts mes_UNI, temp
    ldi temp, 0
    sts mes_DEC, temp
	;habilitar interrupciones globales
    sei

/****************************************/
MAIN_LOOP:
    ;Actualizar LEDs de modo y puntos
    rcall actualizar_leds
    ;Seleccionar display segun modo
    cpi modo, 2
    breq ml_fecha
    cpi modo, 3
    breq ml_fecha
    cpi modo, 4
    breq ml_alarma
    rcall mux_hora
    rjmp MAIN_LOOP
ml_fecha:
    rcall mux_fecha
    rjmp MAIN_LOOP
ml_alarma:
    rcall mux_alarma
    rjmp MAIN_LOOP

/****************************************/
;Subrutina: multiplexar display de HORA (HH:MM)
mux_hora:
    ;Unidades Minutos (PB2/D10)
    cbi PORTB, 2
    cbi PORTB, 3
    cbi PORTB, 4
    cbi PORTB, 5
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, contUNI_M
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display  
    sbi PORTB, 2
    rcall delay_mux
    cbi PORTB, 2

    ;Decenas Minutos (PB4/D12)
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, contDEC_M
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 4
    rcall delay_mux
    cbi PORTB, 4

    ;Unidades Horas (PB3/D11)
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, contUNI_H
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 3
    rcall delay_mux
    cbi PORTB, 3

    ;Decenas Horas (PB5/D13)
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, contDEC_H
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 5
    rcall delay_mux
    cbi PORTB, 5
    ret

/****************************************/
;Subrutina: multiplexar display de FECHA (MM;DD)
mux_fecha:
    lds r26, dia_UNI
    lds r27, dia_DEC
    lds r28, mes_UNI
    lds r29, mes_DEC

    ;Unidades Dia
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r26
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 2
    rcall delay_mux
    cbi PORTB, 2

    ;Decenas Dia
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r27
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 4
    rcall delay_mux
    cbi PORTB, 4

    ;Unidades Mes
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r28
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 3
    rcall delay_mux
    cbi PORTB, 3

    ;Decenas Mes
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r29
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 5
    rcall delay_mux
    cbi PORTB, 5
    ret

/****************************************/
;Subrutina: multiplexar display de ALARMA (muestra hora configurada)
mux_alarma:
    lds r26, alarma_UNI_M
    lds r27, alarma_DEC_M
    lds r28, alarma_UNI_H
    lds r29, alarma_DEC_H

    ;Unidades Minutos Alarma
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r26
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 2
    rcall delay_mux
    cbi PORTB, 2

    ;Decenas Minutos Alarma
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r27
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 4
    rcall delay_mux
    cbi PORTB, 4

    ;Unidades Horas Alarma
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r28
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 3
    rcall delay_mux
    cbi PORTB, 3

    ;Decenas Horas Alarma
    ldi ZL, low(TABLA << 1)
    ldi ZH, high(TABLA << 1)
    add ZL, r29
    clr temp
    adc ZH, temp
    lpm patron_hex, Z
    rcall escribir_display
    sbi PORTB, 5
    rcall delay_mux
    cbi PORTB, 5
    ret

/****************************************/
;Subrutina: actualizar LEDs de modo y puntos parpadeantes
actualizar_leds:
    ;LEDs dos puntos (PC5): parpadean segun tick_500ms bit 0
    lds temp, tick_500ms
    sbrc temp, 0
    rjmp puntos_off
    sbi PORTC, 5
    rjmp puntos_done
puntos_off:
    cbi PORTC, 5
puntos_done:

    ;LED Hora (PB0) y LED Fecha (PB1) segun modo
    cpi modo, 0
    breq al_hora_on
    cpi modo, 1
    breq al_hora_parpadea
    cpi modo, 2
    breq al_fecha_on
    cpi modo, 3
    breq al_fecha_parpadea
    ;modo 4: ambos LEDs apagados
    cbi PORTB, 0
    cbi PORTB, 1
    ret

al_hora_on:
    sbi PORTB, 0
    cbi PORTB, 1
    ret

al_hora_parpadea:
    cbi PORTB, 1
    lds temp, tick_500ms
    sbrc temp, 0
    rjmp al_hora_off
    sbi PORTB, 0
    ret
al_hora_off:
    cbi PORTB, 0
    ret

al_fecha_on:
    cbi PORTB, 0
    sbi PORTB, 1
    ret

al_fecha_parpadea:
    cbi PORTB, 0
    lds temp, tick_500ms
    sbrc temp, 0
    rjmp al_fecha_off
    sbi PORTB, 1
    ret
al_fecha_off:
    cbi PORTB, 1
    ret

/****************************************/
;Subrutina: escribir patron en PORTD preservando PD7 (buzzer)
;Entrada: patron_hex = patron de segmentos (bits 0-6)
;PD7 no se toca, el buzzer sigue en su estado actual
escribir_display:
    in temp2, PORTD        ;leer estado actual de PORTD
    andi temp2, 0x80       ;guardar solo bit 7 (buzzer)
    mov temp, patron_hex
    andi temp, 0x7F        ;asegurar que patron no toque bit 7
    or temp, temp2         ;combinar patron con estado del buzzer
    out PORTD, temp
    ret

/****************************************/
;Delay para mux
delay_mux:
    ldi r30, 67 ;67
dm_outer:
    ldi temp2, 255
dm_inner:
    dec temp2
    brne dm_inner
    dec r30
    brne dm_outer
    ret
/****************************************/
;---------------------------------------INTERRUPCIONES------------------------------------
/****************************************/
;Cada 1 segundo cambia esto
ISR_TMR1:
    push temp
    in temp, SREG
    push temp

    ;Contar 60 segundos antes de incrementar minuto
    lds temp, cont_segundos
    inc temp
    sts cont_segundos, temp
    cpi temp, 60
    brne t1_fin            ;aun no llega a 60 segundos
    ldi temp, 0
    sts cont_segundos, temp

    ;60 segundos cumplidos - incrementar minutos
    inc contUNI_M
    cpi contUNI_M, 10
    brne t1_check_alarma
    clr contUNI_M
    inc contDEC_M
    cpi contDEC_M, 6
    brne t1_check_alarma
    clr contDEC_M
    inc contUNI_H
    cpi contUNI_H, 10
    brne t1_check_hora24
    clr contUNI_H
    inc contDEC_H
t1_check_hora24:
    cpi contDEC_H, 2
    brne t1_check_alarma
    cpi contUNI_H, 4
    brne t1_check_alarma
    clr contUNI_H
    clr contDEC_H
    rcall incrementar_dia_automatico

t1_check_alarma:
    ;Si alarma ya esta sonando, no volver a activar
    lds temp, alarma_activa
    cpi temp, 1
    breq t1_fin

    ;Comparar hora actual con hora de alarma
    lds temp, alarma_UNI_M
    cp contUNI_M, temp
    brne t1_fin
    lds temp, alarma_DEC_M
    cp contDEC_M, temp
    brne t1_fin
    lds temp, alarma_UNI_H
    cp contUNI_H, temp
    brne t1_fin
    lds temp, alarma_DEC_H
    cp contDEC_H, temp
    brne t1_fin
    ;Coincide - activar alarma
    ldi temp, 1
    sts alarma_activa, temp
    sbi PORTD, 7

t1_fin:
    pop temp
    out SREG, temp
    pop temp
    reti

/****************************************/
;este timer va cada 500ms para parpadeo de leds de enmedio de los displays
;el tempo tambien se usa para indicar el modo de configuración, alarma, fhecha y hora
ISR_TMR0:
    push temp
    in temp, SREG
    push temp
    push temp2

    lds temp, overflow_cnt
    inc temp
    cpi temp, 30           
    brne t0_fin
    clr temp

    ;Alternar tick_500ms para parpadeos
    lds temp2, tick_500ms
    inc temp2
    sts tick_500ms, temp2

    ;
    cpi modo, 4
    brne t0_fin
    lds temp2, alarma_activa
    cpi temp2, 1
    breq t0_fin            ;si alarma sonando, no interferir
    lds temp2, tick_500ms
    andi temp2, 0x03       ;ciclo de 4 estados (0,1,2,3)
    cpi temp2, 0
    brne t0_pitido_off
    sbi PORTD, 7           ;pitido ON (estado 0 del ciclo)
    rjmp t0_fin
t0_pitido_off:
    cbi PORTD, 7           ;pitido OFF (estados 1,2,3)

t0_fin:
    sts overflow_cnt, temp
    pop temp2
    pop temp
    out SREG, temp
    pop temp
    reti

/****************************************/

;estado actual vs anterior para detectar solo la presion
ISR_PCINT1:
    push temp
    in temp, SREG
    push temp
    push temp2

    in temp, PINC                  ; estado actual de PINC
    lds temp2, estado_ant_C        ; estado anterior
    sts estado_ant_C, temp         ; guardar nuevo estado como anterior

    ;XOR comparando el estado inicial con los que se tocan
    eor temp2, temp

    com temp
    and temp2, temp
    com temp                       

    andi temp2, 0x1F
    breq fin_pcint1

    ;verificar si alarma esta sonando - solo modo apaga
    lds temp, alarma_activa
    cpi temp, 1
    brne pcint1_normal

    ;alarma sonando: boton modo (PC4) la apaga, ignorar resto
    sbrs temp2, PC4
    rjmp fin_pcint1
    ldi temp, 0
    sts alarma_activa, temp
    cbi PORTD, 7
    rjmp fin_pcint1

pcint1_normal:
    ;Boton Modo (PC4)
    sbrs temp2, PC4
    rjmp pcint1_up_hora
    rcall cambiar_modo
    rjmp fin_pcint1

pcint1_up_hora:
    ;Up Hora (PC0)
    sbrs temp2, PC0
    rjmp pcint1_down_hora
    rcall inc_segun_modo_hora
    rjmp fin_pcint1

pcint1_down_hora:
    ;Down Hora (PC1)
    sbrs temp2, PC1
    rjmp pcint1_up_min
    rcall dec_segun_modo_hora
    rjmp fin_pcint1

pcint1_up_min:
    ;Up Minuto (PC2)
    sbrs temp2, PC2
    rjmp pcint1_down_min
    rcall inc_segun_modo_min
    rjmp fin_pcint1

pcint1_down_min:
    ;Down Minuto (PC3)
    sbrs temp2, PC3
    rjmp fin_pcint1
    rcall dec_segun_modo_min

fin_pcint1:
    pop temp2
    pop temp
    out SREG, temp
    pop temp
    reti

/****************************************/
; Cambiar modo: ciclo 0->1->2->3->4->0
cambiar_modo:
    inc modo
    cpi modo, 5
    brne cm_ok
    clr modo
cm_ok:
    ret

/****************************************/
;Incremento segun modo 
inc_segun_modo_hora:
    cpi modo, 1
    breq ish_hora
    cpi modo, 3
    breq ish_dia
    cpi modo, 4
    brne ish_ret
    rjmp ish_alarma_hora
ish_ret:
    ret

ish_hora:
    inc contUNI_H
    cpi contUNI_H, 10
    brne ish_h_check24
    clr contUNI_H
    inc contDEC_H
ish_h_check24:
    cpi contDEC_H, 2
    brne ish_h_ok
    cpi contUNI_H, 4
    brne ish_h_ok
    clr contUNI_H
    clr contDEC_H
ish_h_ok:
    ret

ish_dia:
    lds r26, dia_UNI
    lds r27, dia_DEC
    lds r28, mes_UNI
    lds r29, mes_DEC
    inc r26
    cpi r26, 10
    brne ish_d_checkmax
    clr r26
    inc r27
ish_d_checkmax:
    ;Obtener maximo dias del mes
    rcall get_max_dias     ;resultado en r22
    ;Dia actual = r27*10 + r26
    push r22
    ldi temp, 10
    mul r27, temp
    pop r22
    add r0, r26            ;r0 = dia actual
    cp r0, r22             ;comparar con maximo
    brlo ish_d_ok
    ldi r26, 1             ;overflow: volver a dia 1
    clr r27
ish_d_ok:
    sts dia_UNI, r26
    sts dia_DEC, r27
    ret

ish_alarma_hora:
    lds r26, alarma_UNI_H
    lds r27, alarma_DEC_H
    inc r26
    cpi r26, 10
    brne ish_ah_check24
    clr r26
    inc r27
ish_ah_check24:
    cpi r27, 2
    brne ish_ah_ok
    cpi r26, 4
    brne ish_ah_ok
    clr r26
    clr r27
ish_ah_ok:
    sts alarma_UNI_H, r26
    sts alarma_DEC_H, r27
    ret

/****************************************/
;Decremento segun modo - botones Down Hora (PC1)
dec_segun_modo_hora:
    cpi modo, 1
    breq dsh_hora
    cpi modo, 3
    breq dsh_dia
    cpi modo, 4
    brne dsh_ret
    rjmp dsh_alarma_hora
dsh_ret:
    ret

dsh_hora:
    cpi contUNI_H, 0
    brne dsh_h_dec_uni
    cpi contDEC_H, 0
    brne dsh_h_dec_dec
    ldi contUNI_H, 3       ; underflow 00 -> 23
    ldi contDEC_H, 2
    ret
dsh_h_dec_dec:
    dec contDEC_H
    ldi contUNI_H, 9
    ret
dsh_h_dec_uni:
    dec contUNI_H
    ret

dsh_dia:
    lds r26, dia_UNI
    lds r27, dia_DEC
    lds r28, mes_UNI
    lds r29, mes_DEC
    ;Verificar si estamos en dia 1
    cpi r26, 1
    brne dsh_d_dec_normal
    cpi r27, 0
    brne dsh_d_dec_normal
    ;Dia 1: underflow al maximo del mes
    rcall get_max_dias     ;maximo en r22
    mov temp, r22
    clr r27
dsh_d_div:
    cpi temp, 10
    brlo dsh_d_div_done
    inc r27
    subi temp, 10
    rjmp dsh_d_div
dsh_d_div_done:
    mov r26, temp
    sts dia_UNI, r26
    sts dia_DEC, r27
    ret
dsh_d_dec_normal:
    cpi r26, 0
    brne dsh_d_uni
    dec r27
    ldi r26, 9
    sts dia_UNI, r26
    sts dia_DEC, r27
    ret
dsh_d_uni:
    dec r26
    sts dia_UNI, r26
    ret

dsh_alarma_hora:
    lds r26, alarma_UNI_H
    lds r27, alarma_DEC_H
    cpi r26, 0
    brne dsh_ah_uni
    cpi r27, 0
    brne dsh_ah_dec
    ldi r26, 3             ;underflow 00 -> 23
    ldi r27, 2
    sts alarma_UNI_H, r26
    sts alarma_DEC_H, r27
    ret
dsh_ah_dec:
    dec r27
    ldi r26, 9
    sts alarma_UNI_H, r26
    sts alarma_DEC_H, r27
    ret
dsh_ah_uni:
    dec r26
    sts alarma_UNI_H, r26
    ret

/****************************************/
;Incremento segun modo - botones Up Minuto (PC2)

inc_segun_modo_min:
    cpi modo, 1
    breq ism_min
    cpi modo, 3
    breq ism_mes
    cpi modo, 4
    brne ism_ret
    rjmp ism_alarma_min
ism_ret:
    ret

ism_min:
    inc contUNI_M
    cpi contUNI_M, 10
    brne ism_m_ok
    clr contUNI_M
    inc contDEC_M
    cpi contDEC_M, 6
    brne ism_m_ok
    clr contDEC_M
ism_m_ok:
    ret

ism_mes:
    lds r28, mes_UNI
    lds r29, mes_DEC
    inc r28
    cpi r28, 10
    brne ism_mes_check12
    clr r28
    inc r29
ism_mes_check12:
    ;mes = r29*10 + r28, maximo 12
    push r28
    ldi temp, 10
    mul r29, temp
    pop r28
    add r0, r28
    mov temp2, r0
    cpi temp2, 13
    brlo ism_mes_ok
    ldi r28, 1    ;overflow: volver a enero
    clr r29
ism_mes_ok:
    sts mes_UNI, r28
    sts mes_DEC, r29
    rcall validar_dia_en_mes
    ret

ism_alarma_min:
    lds r26, alarma_UNI_M
    lds r27, alarma_DEC_M
    inc r26
    cpi r26, 10
    brne ism_am_check60
    clr r26
    inc r27
ism_am_check60:
    cpi r27, 6
    brne ism_am_ok
    clr r26
    clr r27
ism_am_ok:
    sts alarma_UNI_M, r26
    sts alarma_DEC_M, r27
    ret

/****************************************/
;Decremento segun modo - botones Down Minuto (PC3)
dec_segun_modo_min:
    cpi modo, 1
    breq dsm_min
    cpi modo, 3
    breq dsm_mes
    cpi modo, 4
    brne dsm_ret
    rjmp dsm_alarma_min
dsm_ret:
    ret

dsm_min:
    cpi contUNI_M, 0
    brne dsm_m_uni
    cpi contDEC_M, 0
    brne dsm_m_dec
    ldi contUNI_M, 9       ;underflow 00 -> 59
    ldi contDEC_M, 5
    ret
dsm_m_dec:
    dec contDEC_M
    ldi contUNI_M, 9
    ret
dsm_m_uni:
    dec contUNI_M
    ret

dsm_mes:
    lds r28, mes_UNI
    lds r29, mes_DEC
    ;Verificar si estamos en mes 1
    cpi r28, 1
    brne dsm_mes_normal
    cpi r29, 0
    brne dsm_mes_normal
    ;Mes 1: underflow a diciembre (12)
    ldi r28, 2
    ldi r29, 1
    sts mes_UNI, r28
    sts mes_DEC, r29
    rcall validar_dia_en_mes
    ret
dsm_mes_normal:
    cpi r28, 0
    brne dsm_mes_uni
    dec r29
    ldi r28, 9
    sts mes_UNI, r28
    sts mes_DEC, r29
    rcall validar_dia_en_mes
    ret
dsm_mes_uni:
    dec r28
    sts mes_UNI, r28
    rcall validar_dia_en_mes
    ret

dsm_alarma_min:
    lds r26, alarma_UNI_M
    lds r27, alarma_DEC_M
    cpi r26, 0
    brne dsm_am_uni
    cpi r27, 0
    brne dsm_am_dec
    ldi r26, 9             ;underflow 00 -> 59
    ldi r27, 5
    sts alarma_UNI_M, r26
    sts alarma_DEC_M, r27
    ret
dsm_am_dec:
    dec r27
    ldi r26, 9
    sts alarma_UNI_M, r26
    sts alarma_DEC_M, r27
    ret
dsm_am_uni:
    dec r26
    sts alarma_UNI_M, r26
    ret

/****************************************/
get_max_dias:
    push temp
    ldi temp, 10
    mul r29, temp          ;r0 = r29*10
    add r0, r28            ;r0 = mes total (1-12)
    ldi ZL, low(DIAS_MES << 1)
    ldi ZH, high(DIAS_MES << 1)
    add ZL, r0
    clr temp
    adc ZH, temp
    lpm r22, Z             ;r22 = dias maximos
    pop temp
    ret

/****************************************/
;validar que el dia no exceda el maximo del mes, siempre despues de cambiar mes
validar_dia_en_mes:
    push r26
    push r27
    push r28
    push r29
    push r22

    lds r26, dia_UNI
    lds r27, dia_DEC
    lds r28, mes_UNI
    lds r29, mes_DEC
    rcall get_max_dias     ;r22 = max dias

    ;Dia actual = r27*10 + r26
    push r22
    ldi temp, 10
    mul r27, temp
    pop r22
    add r0, r26            ;r0 = dia actual
    cp r0, r22
    brlo vdm_ok
    ;Dia excede maximo: ajustar al maximo del mes
    mov temp, r22
    clr r27
vdm_div:
    cpi temp, 10
    brlo vdm_div_done
    inc r27
    subi temp, 10
    rjmp vdm_div
vdm_div_done:
    mov r26, temp
    sts dia_UNI, r26
    sts dia_DEC, r27
vdm_ok:
    pop r22
    pop r29
    pop r28
    pop r27
    pop r26
    ret

/****************************************/
;Subrutina: incrementar dia automaticamente al cambiar de dia (llamada por Timer1)
incrementar_dia_automatico:
    push temp
    push temp2
    push r22
    push r26
    push r27
    push r28
    push r29

    lds r26, dia_UNI
    lds r27, dia_DEC
    lds r28, mes_UNI
    lds r29, mes_DEC
    rcall get_max_dias     ;r22 = max dias del mes actual

    ;Incrementar dia
    inc r26
    cpi r26, 10
    brne ida_check_max
    clr r26
    inc r27
ida_check_max:
    push r22
    ldi temp, 10
    mul r27, temp
    pop r22
    add r0, r26            ;r0 = dia nuevo
    cp r0, r22
    brlo ida_ok
    ;Overflow de dia: ir a dia 1 del siguiente mes
    ldi r26, 1
    clr r27
    sts dia_UNI, r26
    sts dia_DEC, r27
    ;Incrementar mes
    inc r28
    cpi r28, 10
    brne ida_check_mes12
    clr r28
    inc r29
ida_check_mes12:
    push r28
    ldi temp, 10
    mul r29, temp
    pop r28
    add r0, r28
    mov temp2, r0
    cpi temp2, 13
    brlo ida_mes_ok
    ldi r28, 1             ;overflow de mes: volver a enero
    clr r29
ida_mes_ok:
    sts mes_UNI, r28
    sts mes_DEC, r29
    rjmp ida_fin
ida_ok:
    sts dia_UNI, r26
    sts dia_DEC, r27
ida_fin:
    pop r29
    pop r28
    pop r27
    pop r26
    pop r22
    pop temp2
    pop temp
    ret
