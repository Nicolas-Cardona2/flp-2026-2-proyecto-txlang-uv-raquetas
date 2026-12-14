#lang eopl
;Autores: Nicolas Cardona 2477349, Laura Sofía Echeverry González 2477067, Santiago Serrano Morales 2477006, Samuel Peña Jaramillo 2477399

#|
  Fachada del interpretador de TxLang-UV: reune los modulos de src/
  y los vuelve a exportar.
|#

(require "src/sintaxis.rkt"
         "src/unparse.rkt"
         "src/ambiente.rkt"
         "src/almacen.rkt"
         "src/valores.rkt"
         "src/tipos.rkt"
         "src/interprete.rkt"
         "src/interfaz.rkt")

(provide (all-from-out "src/sintaxis.rkt")
         (all-from-out "src/unparse.rkt")
         (all-from-out "src/ambiente.rkt")
         (all-from-out "src/almacen.rkt")
         (all-from-out "src/valores.rkt")
         (all-from-out "src/tipos.rkt")
         (all-from-out "src/interprete.rkt")
         (all-from-out "src/interfaz.rkt"))

