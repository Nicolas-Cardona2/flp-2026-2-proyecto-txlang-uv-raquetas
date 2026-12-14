#lang eopl
;Autores: Santiago Serrano Morales 2477006, Nicolás Cardona García 2477349

(require "sintaxis.rkt")
(require "unparse.rkt")

#|
  Chequeador estatico de tipos de TxLang-UV.
|#

; Ambiente de tipos

(define-datatype ambiente-tipos ambiente-tipos?
  (ambiente-tipos-vacio)

  (ambiente-tipos-extendido
    (nombre symbol?)
    (tipo-variable (lambda (t) (or (tipo? t) (eq? t tipo-abort))))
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
        (let ((tipos-valores (map (lambda (v) (tipo-expresion v amb)) valores)))
          (let ((t (tipo-expresion cuerpo
                     (extendido-ambiente-tipos variables tipos-valores amb))))
            (if (memv tipo-abort tipos-valores) tipo-abort t))))

      (ref-exp (expresion)
        (let ((t (tipo-expresion expresion amb)))
          (if (eq? t tipo-abort) tipo-abort (ref-tipo t))))

      (deref-exp (expresion)
        (let ((t (tipo-expresion expresion amb)))
          (if (eq? t tipo-abort) tipo-abort
              (cases tipo t
                (ref-tipo (interno) interno)
                (else (eopl:error 'tipo-expresion "deref requiere una referencia, se encontro ~s" t))))))

      (set-exp (expresion-referencia expresion-valor)
        (let ((r (tipo-expresion expresion-referencia amb))
              (v (tipo-expresion expresion-valor amb)))
          (if (eq? r tipo-abort) tipo-abort
              (cases tipo r
                (ref-tipo (interno)
                  (if (tipos-compatibles? interno v)
                      (if (eq? v tipo-abort) tipo-abort (unit-tipo))
                      (eopl:error 'tipo-expresion "set esperaba tipo ~s, se encontro ~s" interno v)))
                (else (eopl:error 'tipo-expresion "set requiere una referencia, se encontro ~s" r))))))

      (proc-exp (parametros tipos cuerpo)
        (let ((ambiente-parametros
               (extendido-ambiente-tipos parametros tipos amb)))
          (let ((tipo-cuerpo
                 (tipo-expresion cuerpo ambiente-parametros)))
            (proc-tipo tipos
             (if (eq? tipo-cuerpo tipo-abort)
                 tipo-retorno-abort
                 tipo-cuerpo)))))

      (apply-exp (operador argumentos)
                 (let ((t (tipo-expresion operador amb)))
                   (if (eq? t tipo-abort)
                       (begin
                         (map (lambda (a)
                                (tipo-expresion a amb))
                              argumentos)
                         tipo-abort)
                       (cases tipo t
                         (proc-tipo (tipos-parametros tipo-retorno)
                                    (if (= (length argumentos)
                                           (length tipos-parametros))
                                        (if (revisar-argumentos-aplicacion
                                             argumentos tipos-parametros amb)
                                            tipo-abort
                                            (if (equal? tipo-retorno
                                                        tipo-retorno-abort)
                                                tipo-abort
                                                tipo-retorno))
                                        (eopl:error 'tipo-expresion
                                                    "la funcion esperaba ~s argumentos, se recibieron ~s"
                                                    (length tipos-parametros)
                                                    (length argumentos))))
                         (else
                          (eopl:error 'tipo-expresion
                                      "apply requiere una funcion, se encontro ~s"
                                      t))))))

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
           (if (tipos-compatibles? (string-tipo) tipo-mensaje)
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
                 (if (revisar-campos-registro campos valores campos-declarados tipos-declarados amb)
                     tipo-abort
                     (registro-tipo nombre))))))

      (field-exp (expresion nombre-campo)
        (let ((t (tipo-expresion expresion amb)))
          (if (eq? t tipo-abort) tipo-abort
              (cases tipo t
                (registro-tipo (nombre-registro)
                  (let ((datos (buscar-registro nombre-registro amb)))
                    (buscar-tipo-campo nombre-campo (car datos) (cadr datos))))
                (else (eopl:error 'tipo-expresion "field requiere un registro, se encontro ~s" t))))))
     
      (begin-exp (primera otras)
        (let ((todas (cons primera otras)))
          (letrec ((revisar
                    (lambda (expresiones)
                      (if (null? (cdr expresiones))
                          (tipo-expresion (car expresiones) amb)
                          (let ((primero (tipo-expresion (car expresiones) amb))
                                 (resto (revisar (cdr expresiones))))
                             (if (eq? primero tipo-abort) tipo-abort resto))))))
            (revisar todas))))

      (if-exp (condicion entonces condiciones-elif cuerpos-elif sino)
        (let ((c (tipo-expresion condicion amb)))
          (cond
            ((eq? c tipo-abort) tipo-abort)
            ((not (tipos-compatibles? (bool-tipo) c))
             (eopl:error 'tipo-expresion "la condicion del if debe ser bool"))
            (else
             (let ((t (unificar-ramas (tipo-expresion entonces amb)
                                      (tipo-expresion sino amb))))
               (revisar-elif condiciones-elif cuerpos-elif t amb))))))

      (while-exp (condicion cuerpo)
        (let ((c (tipo-expresion condicion amb)))
          (if (not (tipos-compatibles? (bool-tipo) c))
              (eopl:error 'tipo-expresion "la condicion del while debe ser bool")
              (begin
                (tipo-expresion cuerpo amb)
                (if (eq? c tipo-abort) tipo-abort (unit-tipo))))))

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
                 (if (revisar-argumentos-cadena argumentos amb)
                     tipo-abort (string-tipo))))
          
           (length-prim ()
             (revisar-primitiva-unaria argumentos amb 'length (string-tipo) (int-tipo)))

           (to-string-prim ()
             (revisar-primitiva-unaria argumentos amb 'to-string #f (string-tipo)))

           (to-number-prim ()
             (revisar-primitiva-unaria argumentos amb 'to-number (string-tipo) (int-tipo)))

           (print-prim ()
             (revisar-primitiva-unaria argumentos amb 'print #f (unit-tipo)))
          
 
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

(define unificar-ramas
  (lambda (a b)
    (cond
      ((eq? a tipo-abort) b)
      ((eq? b tipo-abort) a)
      ((equal? a b) a)
      (else (eopl:error 'tipo-expresion "las ramas del if deben tener el mismo tipo")))))

(define revisar-elif
  (lambda (condiciones cuerpos tipo-esperado amb)
    (if (null? condiciones)
        tipo-esperado
        (let ((c (tipo-expresion (car condiciones) amb)))
          (cond
            ((eq? c tipo-abort) tipo-abort)
            ((not (tipos-compatibles? (bool-tipo) c))
             (eopl:error 'tipo-expresion "la condicion del elif debe ser bool"))
            (else
             (let ((t (tipo-expresion (car cuerpos) amb)))
               (revisar-elif (cdr condiciones) (cdr cuerpos)
                             (unificar-ramas tipo-esperado t) amb))))))))

; Funcion Auxiliar para apply-exp

(define revisar-argumentos-aplicacion
  (lambda (argumentos tipos-parametros amb)
    (if (null? argumentos) #f
        (let ((t (tipo-expresion (car argumentos) amb)))
          (if (tipos-compatibles? (car tipos-parametros) t)
              (let ((resto (revisar-argumentos-aplicacion (cdr argumentos) (cdr tipos-parametros) amb)))
                (or (eq? t tipo-abort) resto))
              (eopl:error 'tipo-expresion "argumento esperaba tipo ~s, se encontro ~s" (car tipos-parametros) t))))))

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
             (if (tipos-compatibles? (car tipos-retorno) tipo-cuerpo)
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

; Tipo interno para procedimientos cuyo cuerpo siempre aborta (para pruebas extras y que cumpla absolutamente todo
(define tipo-retorno-abort
  (registro-tipo (string->symbol "#retorno-abort")))

(define tipos-compatibles?
  (lambda (esperado encontrado)
    (cond
      ((eq? encontrado tipo-abort) #t)
      ((and (tipo? esperado) (tipo? encontrado))
       (cases tipo esperado
         (proc-tipo (tipos-parametros-esperados retorno-esperado)
           (cases tipo encontrado
             (proc-tipo (tipos-parametros-encontrados retorno-encontrado)
               (and
                (equal? tipos-parametros-esperados tipos-parametros-encontrados)
                (or (equal? retorno-encontrado tipo-retorno-abort)
                    (tipos-compatibles? retorno-esperado retorno-encontrado))))
             (else #f)))
         (else (equal? esperado encontrado))))
      (else (equal? esperado encontrado)))))


; Revisa los campos de una construccion new

(define revisar-campos-registro
  (lambda (campos valores campos-declarados tipos-declarados amb)
    (if (null? campos)
        #f
        (if (memv (car campos) (cdr campos))
            (eopl:error 'tipo-expresion "campo repetido: ~s" (car campos))
            (let ((tipo-esperado
                   (buscar-tipo-campo
                    (car campos)
                    campos-declarados
                    tipos-declarados))
                  (tipo-valor
                   (tipo-expresion (car valores) amb)))
               (if (tipos-compatibles? tipo-esperado tipo-valor)
                   (let ((resto (revisar-campos-registro
                                  (cdr campos) (cdr valores)
                                  campos-declarados tipos-declarados amb)))
                     (or (eq? tipo-valor tipo-abort) resto))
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
        (eopl:error 'tipo-expresion "la operacion ~s requiere dos operandos" nombre)
        (let ((a (tipo-expresion (car argumentos) amb))
              (b (tipo-expresion (cadr argumentos) amb)))
          (let ((numericos (and (tipo-numerico-compatible? a)
                                (tipo-numerico-compatible? b)))
                (aborta (or (eq? a tipo-abort) (eq? b tipo-abort))))
            (if (memv nombre '(> < >= <=))
                (if numericos
                    (if aborta tipo-abort (bool-tipo))
                    (eopl:error 'tipo-expresion "la operacion ~s requiere operandos numericos" nombre))
                (if (or aborta (equal? a b) numericos)
                    (if aborta tipo-abort (bool-tipo))
                    (eopl:error 'tipo-expresion "los operandos de ~s deben ser del mismo tipo o numericos" nombre))))))))

(define tipo-numerico-compatible?
  (lambda (t)
    (or (tipos-compatibles? (int-tipo) t)
        (tipos-compatibles? (float-tipo) t))))

(define revisar-argumentos-logicos
  (lambda (argumentos amb)
    (revisar-argumentos-tipo argumentos amb (bool-tipo) 'bool)))

(define revisar-operacion-logica
  (lambda (argumentos amb nombre cantidad)
    (if (not (= (length argumentos) cantidad))
        (eopl:error 'tipo-expresion "la operacion ~s requiere ~s operandos" nombre cantidad)
        (if (revisar-argumentos-logicos argumentos amb) tipo-abort (bool-tipo)))))

(define revisar-argumentos-cadena
  (lambda (argumentos amb)
    (revisar-argumentos-tipo argumentos amb (string-tipo) 'string)))

(define revisar-argumentos-tipo
  (lambda (argumentos amb esperado nombre)
    (if (null? argumentos) #f
        (let ((t (tipo-expresion (car argumentos) amb)))
          (if (tipos-compatibles? esperado t)
              (let ((resto (revisar-argumentos-tipo (cdr argumentos) amb esperado nombre)))
                (or (eq? t tipo-abort) resto))
              (eopl:error 'tipo-expresion "se esperaba tipo ~s, se encontro ~s" nombre t))))))

(define revisar-primitiva-unaria
  (lambda (argumentos amb nombre esperado resultado)
    (if (not (= (length argumentos) 1))
        (eopl:error 'tipo-expresion "~a requiere 1 operando" nombre)
        (let ((t (tipo-expresion (car argumentos) amb)))
          (if (or (not esperado) (tipos-compatibles? esperado t))
              (if (eq? t tipo-abort) tipo-abort resultado)
              (eopl:error 'tipo-expresion "~a requiere un argumento tipo string" nombre))))))

; Revisa las operaciones aritmeticas binarias


(define revisar-operacion-binaria
  (lambda (argumentos amb nombre solo-enteros?)
    (if (not (= (length argumentos) 2))
        (eopl:error 'tipo-expresion "la operacion ~s requiere dos operandos" nombre)
        (let ((a (tipo-expresion (car argumentos) amb))
              (b (tipo-expresion (cadr argumentos) amb)))
          (cond
            ((and (tipos-compatibles? (int-tipo) a)
                  (tipos-compatibles? (int-tipo) b))
             (if (or (eq? a tipo-abort) (eq? b tipo-abort)) tipo-abort (int-tipo)))
            ((and (not solo-enteros?)
                  (tipos-compatibles? (float-tipo) a)
                  (tipos-compatibles? (float-tipo) b))
             (if (or (eq? a tipo-abort) (eq? b tipo-abort)) tipo-abort (float-tipo)))
            (solo-enteros?
             (eopl:error 'tipo-expresion "la operacion ~s requiere enteros" nombre))
            (else
             (eopl:error 'tipo-expresion "la operacion ~s requiere operandos del mismo tipo numerico" nombre)))))))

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
          (let* ((ambiente-inicial
                  (extender-ambiente-registros
                   registros
                   (ambiente-tipos-vacio)))
                 (t (tipo-expresion expresion ambiente-inicial)))
            (if (eq? t tipo-abort)
                "abort"
                (unparse-tipo t))))))))

(provide (all-defined-out))