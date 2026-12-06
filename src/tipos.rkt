#lang eopl
;Autores: Santiago Serrano Morales 2477006

(require "sintaxis.rkt")

#|
  Chequeador de tipos (realmente es de la segunda entrega pero se adelanta nada mas como para evitar enbutirlo en el interfaz.rkt)
  en la primera entrega no se implementa, chequear-programa deja pasar
  el programa y tipo-del-programa avisa que aun no existe
|#

; Ambiente de tipos

(define-datatype ambiente-tipos ambiente-tipos?
  (ambiente-tipos-vacio)

  (ambiente-tipos-extendido
    (nombre symbol?)
    (tipo-variable tipo?)
    (ambiente-anterior ambiente-tipos?))

  (ambiente-tipos-registro
    (nombre-registro symbol?)
    (campos-registro list?)
    (tipos-registro list?)
    (ambiente-anterior ambiente-tipos?)))

; Buscar el tipo asociado a una variable

(define buscar-tipo
  (lambda (amb nombre)
    (cases ambiente-tipos amb

      (ambiente-tipos-vacio ()
        (eopl:error 'buscar-tipo "identificador sin tipo: ~s" nombre))

      (ambiente-tipos-extendido
       (nombre-guardado tipo-guardado anterior)
        (if (eqv? nombre nombre-guardado)
            tipo-guardado
            (buscar-tipo anterior nombre)))

      (ambiente-tipos-registro
       (nombre-registro campos-registro tipos-registro anterior)
        (buscar-tipo anterior nombre)))))

; Determinar el tipo de una expresion

(define tipo-expresion
  (lambda (exp amb)
    (cases expresion exp

      (lit-exp (valor)
        (int-tipo))

      (flotante-exp (valor)
        (float-tipo))

      (cadena-exp (valor)
        (string-tipo))

      (caracter-exp (valor)
        (char-tipo))

      (true-exp ()
        (bool-tipo))

      (false-exp ()
        (bool-tipo))

      (unit-exp ()
        (unit-tipo))

      (var-exp (nombre)
        (buscar-tipo amb nombre))

      (let-exp (variables valores cuerpo)
        (let ((tipos-valores  
               (map (lambda (valor)
                     (tipo-expresion valor amb))
                   valores)))
        (let ((amb-nuevo
               (extendido-ambiente-tipos
                 variables
                 tipos-valores
                 amb)))
          (tipo-expresion cuerpo amb-nuevo))))

      (ref-exp (expresion)
        (ref-tipo (tipo-expresion expresion amb)))

      (deref-exp (expresion)
        (let ((tipo-referencia
               (tipo-expresion expresion amb)))
          (cases tipo tipo-referencia
            (ref-tipo (tipo-interno)
               tipo-interno)
            (else
             (eopl:error 'tipo-expresion "deref requiere una referencia, se encontro ~s" tipo-referencia)))))

      (set-exp (expresion-referencia expresion-valor)
        (let ((tipo-referencia
               (tipo-expresion expresion-referencia amb)))
          (cases tipo tipo-referencia
            (ref-tipo (tipo-interno)
              (let ((tipo-valor
                     (tipo-expresion expresion-valor amb)))
                (if (equal? tipo-interno tipo-valor)
                    (unit-tipo)
                    (eopl:error 'tipo-expresion "set esperaba tipo ~s, se encontro ~s" tipo-interno tipo-valor))))
              (else (eopl:error 'tipo-expresion "set requiere una referencia, se encontro ~s" tipo-referencia)))))

      (proc-exp (parametros tipos cuerpo)
        (let ((ambiente-parametros
               (extendido-ambiente-tipos parametros tipos amb)))
          (proc-tipo tipos
                     (tipo-expresion cuerpo ambiente-parametros))))

      (apply-exp (operador argumentos)
        (let ((tipo-operador
               (tipo-expresion operador amb)))
          (cases tipo tipo-operador
            (proc-tipo (tipos-parametros tipo-retorno)
              (if (= (length argumentos)
                     (length tipos-parametros))
                  (begin
                    (revisar-argumentos-aplicacion
                     argumentos tipos-parametros amb)
                    tipo-retorno)
                  (eopl:error 'tipo-expresion "la funcion esperaba ~s argumentos, se recibieron ~s"
                        (length tipos-parametros)
                        (length argumentos))))
              (else (eopl:error 'tipo-expresion "apply requiere una funcion, se encontro ~s" tipo-operador)))))

      (letrec-exp (tipos-retorno nombres parametros
                   tipos-parametros cuerpos cuerpo)
        (let ((ambiente-funciones
               (extender-ambiente-letrec
                nombres
                tipos-retorno
                tipos-parametros
                amb)))
          (begin
            (revisar-cuerpos-letrec
             tipos-retorno
             parametros
             tipos-parametros
             cuerpos
             ambiente-funciones)
            (tipo-expresion cuerpo ambiente-funciones))))

      (atomic-exp (expresion-principal nombre-error expresion-manejadora)
        (let ((tipo-principal
               (tipo-expresion expresion-principal amb)))
          (let ((ambiente-manejador
                 (ambiente-tipos-extendido
                  nombre-error
                  (string-tipo)
                  amb)))
            (let ((tipo-manejador
                   (tipo-expresion
                    expresion-manejadora
                    ambiente-manejador)))
              (cond
                [(eq? tipo-principal tipo-abort)
                 tipo-manejador]

                [(eq? tipo-manejador tipo-abort)
                 tipo-principal]

                [(equal? tipo-principal tipo-manejador)
                 tipo-principal]

                [else
                 (eopl:error 'tipo-expresion "atomic esperaba tipo ~s en el manejador, se encontro ~s"
                             tipo-principal
                             tipo-manejador)])))))
      
      (abort-exp (expresion)
        (let ((tipo-mensaje
               (tipo-expresion expresion amb)))
          (if (equal? tipo-mensaje (string-tipo))
              tipo-abort
              (eopl:error 'tipo-expresion "abort esperaba tipo string, se encontro ~s" tipo-mensaje))))

      (new-exp (nombre campos valores)
        (let ((datos-registro
               (buscar-registro nombre amb)))
          (let ((campos-declarados
                 (car datos-registro))
                (tipos-declarados
                 (cadr datos-registro)))
            (if (not (= (length campos)
                        (length campos-declarados)))
                (eopl:error 'tipo-expresion "el registro ~s requiere ~s campos, se recibieron ~s" nombre
                            (length campos-declarados)
                            (length campos))
                (begin
                  (revisar-campos-registro
                   campos
                   valores
                   campos-declarados
                   tipos-declarados
                   amb)
                  (registro-tipo nombre))))))

      (field-exp (expresion nombre-campo)
        (let ((tipo-expresion-registro
               (tipo-expresion expresion amb)))
          (cases tipo tipo-expresion-registro
            (registro-tipo (nombre-registro)
              (let ((datos-registro
                     (buscar-registro nombre-registro amb)))
                (buscar-tipo-campo
                 nombre-campo
                 (car datos-registro)
                 (cadr datos-registro))))
            (else
             (eopl:error 'tipo-expresion "field requiere un registro, se encontro ~s" tipo-expresion-registro)))))
     
      (begin-exp (primera otras)
        (let ((todas (cons primera otras)))
          (letrec ((revisar
                    (lambda (expresiones)
                      (if (null? (cdr expresiones))
                          (tipo-expresion (car expresiones) amb)
                          (begin
                            (tipo-expresion (car expresiones) amb)
                            (revisar (cdr expresiones)))))))
            (revisar todas))))

      (if-exp (condicion entonces condiciones-elif cuerpos-elif sino)
        (let ((tipo-condicion
               (tipo-expresion condicion amb)))
          (if (not (equal? tipo-condicion (bool-tipo)))
              (eopl:error 'tipo-expresion "la condicion del if debe ser bool")
              (let ((tipo-entonces
                     (tipo-expresion entonces amb))
                    (tipo-sino
                     (tipo-expresion sino amb)))
                (let ((tipo-resultante
                       (cond
                         [(eq? tipo-entonces tipo-abort)
                          tipo-sino]

                         [(eq? tipo-sino tipo-abort)
                          tipo-entonces]

                         [(equal? tipo-entonces tipo-sino)
                          tipo-entonces]

                         [else
                          (eopl:error 'tipo-expresion "las ramas del if deben tener el mismo tipo")])))
                  (revisar-elif
                   condiciones-elif
                   cuerpos-elif
                   tipo-resultante
                   amb)
                  tipo-resultante)))))

      (while-exp (condicion cuerpo)
         (let ((tipo-condicion
                (tipo-expresion condicion amb)))
           (if (not (equal? tipo-condicion (bool-tipo)))
               (eopl:error 'tipo-expresion "la condicion del while debe ser bool")

               (begin
                 (tipo-expresion cuerpo amb)
                 (unit-tipo)))))

      ; Primitivas

      (prim-exp (operador argumentos)
        (cases primitiva operador

          (suma-prim ()
            (revisar-operacion-binaria
              argumentos amb '+ #f))

          (resta-prim ()
            (revisar-operacion-binaria
              argumentos amb '- #f))

          (mult-prim ()
            (revisar-operacion-binaria
              argumentos amb '* #f))

          (div-prim ()
            (revisar-operacion-binaria
              argumentos amb '/ #f))

          (mod-prim ()
            (revisar-operacion-binaria
              argumentos amb '% #t))

          (mayor-prim ()
            (revisar-comparacion argumentos amb '>))

          (menor-prim ()
            (revisar-comparacion argumentos amb '<))

          (mayor-igual-prim ()
            (revisar-comparacion argumentos amb '>=))

          (menor-igual-prim ()
            (revisar-comparacion argumentos amb '<=))

          (igual-prim ()
            (revisar-comparacion argumentos amb '=))

          (diferente-prim ()
            (revisar-comparacion argumentos amb '!=))

          (and-prim ()
            (revisar-operacion-logica
              argumentos amb 'and 2))

          (or-prim ()
            (revisar-operacion-logica
              argumentos amb 'or 2))

          (not-prim ()
            (revisar-operacion-logica
              argumentos amb 'not 1))

          (concat-prim ()
            (if (not (= (length argumentos) 2))
                (eopl:error 'tipo-expresion "concat requiere 2 operandos")
                (begin
                  (revisar-argumentos-cadena argumentos amb)
                  (string-tipo))))
          
          (length-prim ()
            (if (not (= (length argumentos) 1))
                (eopl:error 'tipo-expresion "length requiere 1 operando")
                (if (equal? (tipo-expresion (car argumentos) amb)
                            (string-tipo))
                    (int-tipo)
                    (eopl:error 'tipo-expresion "length requiere un argumento tipo string"))))

          (to-string-prim ()
            (if (not (= (length argumentos) 1))
                (eopl:error 'tipo-expresion "to-string requiere 1 operando")
                (let ((tipo-argumento
                       (tipo-expresion (car argumentos) amb)))
                  (if (or (equal? tipo-argumento (int-tipo))
                          (equal? tipo-argumento (float-tipo))
                          (equal? tipo-argumento (string-tipo))
                          (equal? tipo-argumento (bool-tipo))
                          (equal? tipo-argumento (char-tipo))
                          (equal? tipo-argumento (unit-tipo)))
                      (string-tipo)
                      (eopl:error 'tipo-expresion "to-string no acepta este tipo: ~s" tipo-argumento)))))

          (to-number-prim ()
            (if (not (= (length argumentos) 1))
                (eopl:error 'tipo-expresion "to-number requiere 1 operando")
                (if (equal? (tipo-expresion (car argumentos) amb)
                            (string-tipo))
                    (float-tipo)
                    (eopl:error 'tipo-expresion "to-number requiere un argumento tipo string"))))

          (print-prim ()
            (if (not (= (length argumentos) 1))
                (eopl:error 'tipo-expresion
                            "print requiere 1 operando")
                (begin
                  (tipo-expresion (car argumentos) amb)
                  (unit-tipo))))
          
 
    (else
      (eopl:error 'tipo-expresion
                  "primitiva aun no implementada: ~s"
                  operador))))
      
      (else
        (eopl:error 'tipo-expresion "expresion aun no implementada: ~s" exp)))))

; Funciones Auxiliares para tipo-expresion

(define extendido-ambiente-tipos
  (lambda (variables tipos amb)
    (if (null? variables)
        amb
        (extendido-ambiente-tipos
          (cdr variables)
          (cdr tipos)
          (ambiente-tipos-extendido
            (car variables)
            (car tipos)
            amb)))))

(define revisar-elif
  (lambda (condiciones cuerpos tipo-esperado amb)
    (if (null? condiciones)
        tipo-esperado
        (let ((tipo-condicion
               (tipo-expresion (car condiciones) amb))
              (tipo-cuerpo
               (tipo-expresion (car cuerpos) amb)))
          (if (not (equal? tipo-condicion (bool-tipo)))
              (eopl:error 'tipo-expresion "la condicion del elif debe ser bool")
              (if (or (eq? tipo-cuerpo tipo-abort)
                      (equal? tipo-cuerpo tipo-esperado))
                  (revisar-elif
                   (cdr condiciones)
                   (cdr cuerpos)
                   tipo-esperado
                   amb)
                  (eopl:error 'tipo-expresion "las ramas del if deben tener el mismo tipo")))))))

; Funcion Auxiliar para apply-exp

(define revisar-argumentos-aplicacion
  (lambda (argumentos tipos-parametros amb)
    (if (null? argumentos)
        #t
        (let ((tipo-argumento
               (tipo-expresion (car argumentos) amb)))
          (if (equal? tipo-argumento (car tipos-parametros))
              (revisar-argumentos-aplicacion
               (cdr argumentos)
               (cdr tipos-parametros)
               amb)
              (eopl:error 'tipo-expresion "argumento esperaba tipo ~s, se encontro ~s" (car tipos-parametros)
                          tipo-argumento))))))

; Funciones Auxiliar para letrec-exp

(define extender-ambiente-letrec
  (lambda (nombres tipos-retorno tipos-parametros amb)
    (if (null? nombres)
        amb
        (extender-ambiente-letrec
         (cdr nombres)
         (cdr tipos-retorno)
         (cdr tipos-parametros)
         (ambiente-tipos-extendido
          (car nombres)
          (proc-tipo (car tipos-parametros)
                     (car tipos-retorno))
          amb)))))

(define revisar-cuerpos-letrec
  (lambda (tipos-retorno parametros tipos-parametros cuerpos amb)
    (if (null? cuerpos)
        #t
        (let ((ambiente-parametros
               (extendido-ambiente-tipos
                (car parametros)
                (car tipos-parametros)
                amb)))
          (let ((tipo-cuerpo
                 (tipo-expresion
                  (car cuerpos)
                  ambiente-parametros)))
            (if (equal? tipo-cuerpo (car tipos-retorno))
                (revisar-cuerpos-letrec
                 (cdr tipos-retorno)
                 (cdr parametros)
                 (cdr tipos-parametros)
                 (cdr cuerpos)
                 amb)
                (eopl:error 'tipo-expresion "letrec esperaba retorno de tipo ~s, se encontro ~s"
                 (car tipos-retorno)
                 tipo-cuerpo)))))))

; Funcion Auxiliar para registrar las declaraciones record

(define extender-ambiente-registros
  (lambda (registros amb)
    (if (null? registros)
        amb
        (cases decl-registro (car registros)
          (un-registro (nombre campos tipos)
            (extender-ambiente-registros
             (cdr registros)
             (ambiente-tipos-registro
              nombre
              campos
              tipos
              amb)))))))

; Funcion Auxiliar para buscar el tipo declarado de un campo

(define buscar-tipo-campo
  (lambda (nombre campos tipos)
    (if (null? campos)
        (eopl:error 'tipo-expresion
                    "el campo ~s no existe en el registro"
                    nombre)
        (if (eqv? nombre (car campos))
            (car tipos)
            (buscar-tipo-campo
             nombre
             (cdr campos)
             (cdr tipos))))))

; Funcion Auxiliares de abort
; Tipo interno para expresiones que no retornan
(define tipo-abort 'tipo-abort)


; Revisa los campos de una construccion new

(define revisar-campos-registro
  (lambda (campos valores campos-declarados tipos-declarados amb)
    (if (null? campos)
        #t
        (if (memv (car campos) (cdr campos))
            (eopl:error 'tipo-expresion "campo repetido: ~s" (car campos))
            (let ((tipo-esperado
                   (buscar-tipo-campo
                    (car campos)
                    campos-declarados
                    tipos-declarados))
                  (tipo-valor
                   (tipo-expresion (car valores) amb)))
              (if (equal? tipo-esperado tipo-valor)
                  (revisar-campos-registro
                   (cdr campos)
                   (cdr valores)
                   campos-declarados
                   tipos-declarados
                   amb)
                  (eopl:error 'tipo-expresion "campo ~s esperaba tipo ~s, se encontro ~s"
                              (car campos)
                              tipo-esperado
                              tipo-valor)))))))

; Funcion Auxiliar para buscar la declaracion de un registro por su nombre

(define buscar-registro
  (lambda (nombre amb)
    (cases ambiente-tipos amb

      (ambiente-tipos-vacio ()
        (eopl:error 'tipo-expresion
                    "el registro ~s no esta declarado"
                    nombre))

      (ambiente-tipos-extendido
       (nombre-variable tipo-variable anterior)
        (buscar-registro nombre anterior))

      (ambiente-tipos-registro
       (nombre-guardado campos tipos anterior)
        (if (eqv? nombre nombre-guardado)
            (list campos tipos)
            (buscar-registro nombre anterior))))))

; Revisa las operaciones de comparacion

(define revisar-comparacion
  (lambda (argumentos amb nombre)
    (if (not (= (length argumentos) 2))
        (eopl:error 'tipo-expresion
                    "la operacion ~s requiere dos operandos"
                    nombre)
        (let ((tipo-izquierdo
               (tipo-expresion (car argumentos) amb))
              (tipo-derecho
               (tipo-expresion (cadr argumentos) amb)))
          (if (or (equal? nombre '>)
                  (equal? nombre '<)
                  (equal? nombre '>=)
                  (equal? nombre '<=))
              (if (and
                   (or (equal? tipo-izquierdo (int-tipo))
                       (equal? tipo-izquierdo (float-tipo)))
                   (or (equal? tipo-derecho (int-tipo))
                       (equal? tipo-derecho (float-tipo))))
                  (bool-tipo)
                  (eopl:error 'tipo-expresion "la operacion ~s requiere operandos numericos" nombre))
              (if (or
                   (equal? tipo-izquierdo tipo-derecho)
                   (and
                    (or (equal? tipo-izquierdo (int-tipo))
                        (equal? tipo-izquierdo (float-tipo)))
                    (or (equal? tipo-derecho (int-tipo))
                        (equal? tipo-derecho (float-tipo)))))
                  (bool-tipo)
                  (eopl:error 'tipo-expresion "los operandos de ~s deben ser del mismo tipo o numericos" nombre)))))))

(define revisar-argumentos-logicos
  (lambda (argumentos amb)
    (if (null? argumentos)
        #t
        (let ((tipo-argumento
               (tipo-expresion (car argumentos) amb)))
          (if (equal? tipo-argumento (bool-tipo))
              (revisar-argumentos-logicos
               (cdr argumentos) amb)
              (eopl:error 'tipo-expresion "se esperaba tipo bool, se encontro ~s" tipo-argumento))))))

(define revisar-operacion-logica
  (lambda (argumentos amb nombre cantidad)
    (if (not (= (length argumentos) cantidad))
        (eopl:error 'tipo-expresion "la operacion ~s requiere ~s operandos" nombre cantidad)
        (begin
          (revisar-argumentos-logicos argumentos amb)
          (bool-tipo)))))

; Revisa las operaciones aritmeticas de cadena

(define revisar-argumentos-cadena
  (lambda (argumentos amb)
    (if (null? argumentos)
        #t
        (let ((tipo-argumento
               (tipo-expresion (car argumentos) amb)))
          (if (equal? tipo-argumento (string-tipo))
              (revisar-argumentos-cadena
               (cdr argumentos) amb)
              (eopl:error 'tipo-expresion "se esperaba tipo string, se encontro ~s" tipo-argumento))))))

; Revisa las operaciones aritmeticas binarias


(define revisar-operacion-binaria
  (lambda (argumentos amb nombre solo-enteros?)
    (if (not (= (length argumentos) 2))
        (eopl:error 'tipo-expresion "la operacion ~s requiere dos operandos" nombre)
        (let ((tipo-izquierdo
               (tipo-expresion (car argumentos) amb))
              (tipo-derecho
               (tipo-expresion (cadr argumentos) amb)))
          (if solo-enteros?
              (if (and (equal? tipo-izquierdo (int-tipo))
                       (equal? tipo-derecho (int-tipo)))
                  (int-tipo)
                  (eopl:error 'tipo-expresion "la operacion ~s requiere enteros" nombre))
              (if (and
                   (or (equal? tipo-izquierdo (int-tipo))
                       (equal? tipo-izquierdo (float-tipo)))
                   (or (equal? tipo-derecho (int-tipo))
                       (equal? tipo-derecho (float-tipo))))
                  (if (or (equal? tipo-izquierdo (float-tipo))
                          (equal? tipo-derecho (float-tipo)))
                      (float-tipo)
                      (int-tipo))
                  (eopl:error 'tipo-expresion "la operacion ~s requiere operandos numericos" nombre)))))))

; Chequeador de Tipos

(define chequear-programa
  (lambda (pgm)
    (cases programa pgm
      (un-programa (registros expresion)
        (let ((ambiente-inicial
               (extender-ambiente-registros
                registros
                (ambiente-tipos-vacio))))
          (let ((tipo-programa
                 (tipo-expresion expresion ambiente-inicial)))
            tipo-programa))))))

(define tipo-del-programa
  (lambda (texto)
    (let ((pgm (scan&parse texto)))
      (cases programa pgm
        (un-programa (registros expresion)
          (let ((ambiente-inicial
                 (extender-ambiente-registros
                  registros
                  (ambiente-tipos-vacio))))
            (tipo-expresion expresion ambiente-inicial)))))))

(provide (all-defined-out))