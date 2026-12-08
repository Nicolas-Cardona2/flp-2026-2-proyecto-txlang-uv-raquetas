#lang eopl
;Autores: Laura Sofía Echeverry González 2477067, Santiago Serrano Morales 2477006

(require "valores.rkt")

#|
  Almacen de TxLang-UV

  Define el almacenamiento de valores y las operaciones
  para reservar, consultar y modificar posiciones.
|#

#|
  ✮ transacciones ✮
  el almacen lleva una pila de transacciones. cada transaccion guarda:
    - el tamaño del almacen al abrirla, para descartar al revertir
      las celdas creadas adentro.
    - un registro de pares (posicion . valor-anterior), del mas reciente
      al mas antiguo, con una sola entrada por celda: la de su primera
      escritura dentro de esa transaccion.
  la transaccion activa es la cabeza de la pila.  ̊˖𓍢ִ໋❀
|#

(define-datatype transaccion transaccion?
  (una-transaccion
   (tamano integer?)
   (registro list?)))

;;; 1. Definicion del almacen

(define almacen-global '())

;; la pila de transacciones abiertas, la activa va primero
(define pila-transacciones '())

;;; 2. Inicializacion del almacen

#|
  ✮ ademas de vaciar el almacen, vacia la pila: si un programa anterior
  termino con error dentro de un atomic, no debe quedar una transaccion
  abierta para el programa siguiente.
|#
(define inicializar-almacen!
  (lambda ()
    (begin
      (set! almacen-global '())
      (set! pila-transacciones '()))))

;;; 3. Reserva de posiciones

(define nuevo-ref
  (lambda (valor)
    (let ([posicion (length almacen-global)])
      (set! almacen-global
            (append almacen-global (list valor))) posicion)))

;;; 4. Consulta de posiciones

(define obtener-ref
  (lambda (posicion)
    (if (and (integer? posicion)
             (>= posicion 0)
             (< posicion (length almacen-global)))
        (list-ref almacen-global posicion)
        (eopl:error 'obtener-ref "Referencia invalida: ~s" posicion))))

;;; 5. Modificacion de posiciones

(define reemplazar-posicion
  (lambda (lista posicion nuevo-valor)
    (cond
      [(null? lista)
       (eopl:error 'reemplazar-posicion "Posicion inexistente: ~s" posicion)]

      [(zero? posicion)
       (cons nuevo-valor (cdr lista))]

      [else
       (cons (car lista) (reemplazar-posicion (cdr lista) (- posicion 1) nuevo-valor))])))

#|
  ✮ antes de escribir, anota el valor anterior en la transaccion activa
  (si hay una). la escritura en si no cambia.
|#
(define asignar-ref!
  (lambda (posicion nuevo-valor)
    (if (and (integer? posicion)
             (>= posicion 0)
             (< posicion (length almacen-global)))
        (begin
          (registrar-escritura! posicion (list-ref almacen-global posicion))
          (set! almacen-global
                (reemplazar-posicion
                 almacen-global
                 posicion
                 nuevo-valor)))
        (eopl:error 'asignar-ref! "Referencia invalida: ~s" posicion))))

;;; 6. Transacciones ✮⋆ ̇

;; transaccion-activa? : -> boolean
;; #t si hay al menos un bloque atomic abierto.
(define transaccion-activa?
  (lambda ()
    (not (null? pila-transacciones))))

;; abrir-transaccion! : -> void
#|
  apila una transaccion nueva con el registro vacio y el tamaño actual
  del almacen.
|#
(define abrir-transaccion!
  (lambda ()
    (set! pila-transacciones
          (cons (una-transaccion (length almacen-global) '())
                pila-transacciones))))

;; registrada? : integer x lista -> boolean
;; #t si la posicion ya tiene entrada en el registro.
(define registrada?
  (lambda (posicion registro)
    (cond
      [(null? registro) #f]
      [(= posicion (car (car registro))) #t]
      [else (registrada? posicion (cdr registro))])))

;; registrar-escritura! : integer x valor -> void
#|
  sin transaccion activa no hace nada. con una, guarda el valor anterior
  solo si es la primera escritura de la celda en esa transaccion y si la
  celda ya existia al abrirla: las celdas creadas adentro no se registran,
  porque al revertir se descartan.
|#
(define registrar-escritura!
  (lambda (posicion anterior)
    (if (null? pila-transacciones)
        #t
        (cases transaccion (car pila-transacciones)
          (una-transaccion (tamano registro)
            (if (or (>= posicion tamano)
                    (registrada? posicion registro))
                #t
                (set! pila-transacciones
                      (cons (una-transaccion
                             tamano
                             (cons (cons posicion anterior) registro))
                            (cdr pila-transacciones)))))))))

;; restaurar-registro! : lista -> void
;; devuelve cada celda anotada a su valor anterior, del mas reciente al mas
;; antiguo, es decir en orden inverso al de las escrituras.
(define restaurar-registro!
  (lambda (registro)
    (if (null? registro)
        #t
        (begin
          (set! almacen-global
                (reemplazar-posicion almacen-global
                                     (car (car registro))
                                     (cdr (car registro))))
          (restaurar-registro! (cdr registro))))))

;; primeros-n : lista x integer -> lista
;; los primeros n elementos de la lista.
(define primeros-n
  (lambda (lista n)
    (if (zero? n)
        '()
        (cons (car lista) (primeros-n (cdr lista) (- n 1))))))

;; revertir-transaccion! : -> void
#|
  desapila la transaccion activa, restaura las celdas que modifico y
  descarta las celdas creadas dentro. el almacen queda identico al que
  habia al abrirla.  ̊˖𓍢ִ໋❀
|#
(define revertir-transaccion!
  (lambda ()
    (if (null? pila-transacciones)
        (eopl:error 'revertir-transaccion! "No hay transaccion abierta")
        (cases transaccion (car pila-transacciones)
          (una-transaccion (tamano registro)
            (begin
              (set! pila-transacciones (cdr pila-transacciones))
              (restaurar-registro! registro)
              (set! almacen-global (primeros-n almacen-global tamano))))))))

;; agregar-nuevas : lista x lista x integer -> lista
#|
  agrega al registro del padre las entradas del hijo que el padre aun no
  tenia y que son de celdas anteriores a la apertura del padre. las del
  hijo van primero porque son mas recientes.
|#
(define agregar-nuevas
  (lambda (hijo padre tamano-padre)
    (cond
      [(null? hijo) padre]
      [(or (>= (car (car hijo)) tamano-padre)
           (registrada? (car (car hijo)) padre))
       (agregar-nuevas (cdr hijo) padre tamano-padre)]
      [else
       (cons (car hijo)
             (agregar-nuevas (cdr hijo) padre tamano-padre))])))

;; confirmar-transaccion! : -> void
#|
  desapila la transaccion activa y deja las escrituras. si hay una
  transaccion padre, le pasa el registro del hijo: si el padre aborta mas
  tarde, tambien debe deshacer lo que el hijo confirmo.
|#
(define confirmar-transaccion!
  (lambda ()
    (if (null? pila-transacciones)
        (eopl:error 'confirmar-transaccion! "No hay transaccion abierta")
        (cases transaccion (car pila-transacciones)
          (una-transaccion (tamano registro)
            (begin
              (set! pila-transacciones (cdr pila-transacciones))
              (if (null? pila-transacciones)
                  #t
                  (cases transaccion (car pila-transacciones)
                    (una-transaccion (tamano-padre registro-padre)
                      (set! pila-transacciones
                            (cons (una-transaccion
                                   tamano-padre
                                   (agregar-nuevas registro registro-padre tamano-padre))
                                  (cdr pila-transacciones))))))))))))

;;; 7. Exportacion del modulo

(provide (all-defined-out))