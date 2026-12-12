#lang eopl
;Autores: Samuel Peña Jaramillo 2477399

#|
  Bateria de pruebas del interpretador de TxLang-UV: primera entrega.

  Cada prueba compara el texto que devuelve `correr` con el que se espera, o
  comprueba que un programa se rechace. Cubre el scanner, la gramatica,
  unparse (ida y vuelta) y el nucleo de value-of: literales, let, ref/deref/set,
  begin, if/elif/else, while, primitivas, procedimientos, clausuras y letrec.

  Se ejecuta con:  racket pruebas-txlang.rkt
|#

(require (only-in racket/base with-handlers exn:fail? exn-message))
(require "interprete-txlang.rkt")

(define pasadas 0)
(define fallidas 0)

;; Corre el programa y, si aborta, devuelve el mensaje precedido de ERROR.
(define intentar
  (lambda (texto)
    (with-handlers ((exn:fail? (lambda (e) (string-append "ERROR: " (exn-message e)))))
      (correr texto))))

(define empieza-con-error?
  (lambda (texto)
    (and (>= (string-length texto) 5) (string=? (substring texto 0 5) "ERROR"))))

(define verificar
  (lambda (etiqueta obtenido esperado)
    (if (string=? obtenido esperado)
        (begin (set! pasadas (+ pasadas 1))
               (eopl:printf "  ok    ~a~%" etiqueta))
        (begin (set! fallidas (+ fallidas 1))
               (eopl:printf "  FALLA ~a: se esperaba ~s y llegó ~s~%"
                            etiqueta esperado obtenido)))))

;; El programa devuelve el texto esperado.
(define prueba
  (lambda (etiqueta texto esperado)
    (verificar etiqueta (intentar texto) esperado)))

;; el chequeador asigna al programa el tipo esperado
(define prueba-tipo
  (lambda (etiqueta texto esperado)
    (verificar etiqueta
               (with-handlers ((exn:fail? (lambda (e) (string-append "ERROR: " (exn-message e)))))
                 (tipo-del-programa texto))
               esperado)))

;; dl programa se rechaza, por el chequeador o por el interprete
(define prueba-rechazo
  (lambda (etiqueta texto)
    (let ((r (intentar texto)))
      (if (empieza-con-error? r)
          (begin (set! pasadas (+ pasadas 1))
                 (eopl:printf "  ok    ~a  [~a]~%" etiqueta r))
          (begin (set! fallidas (+ fallidas 1))
                 (eopl:printf "  FALLA ~a: se esperaba un rechazo y llegó ~s~%" etiqueta r))))))

;; unparse del arbol de un texto vuelve a parsear al mismo arbol
(define ida-y-vuelta
  (lambda (etiqueta texto)
    (let ((una (unparse (scan&parse texto))))
      (verificar etiqueta (unparse (scan&parse una)) una))))

;;; lexico, gramatica, unparse y nucleo
(eopl:printf "~%== Primera entrega ==~%")

(prueba "literal entero" "42" "42")
(ida-y-vuelta "unparse de un literal" "42")

;; pruebas de ejecucion del nucleo (value-of)

;; 1 literales basicos (flotante, cadena, caracter, booleanos y unit)
(prueba "literales flotante y neg" "-3.14" "-3.14")
(prueba "literal cadena" "\"hola mundo\"" "hola mundo")
(prueba "literal caracter y bool" "if true then 'a' else 'b' end" "a")
(prueba "literal unit" "unit" "unit")

;; 2 ligaduras locales let (verificando que no se vean entre si)
(prueba "let multiple y alcance"
        "let x = 10, y = 20 in let x = +(x, 5), y = x in +(x, y) end end"
        "25")

;; 3 referencias (ref, deref, set) y begin
(prueba "celda mutable y begin"
        "let c = ref(0) in begin set c := +(deref(c), 1); set c := +(deref(c), 1); deref(c) end end"
        "2")

;; 4 if con multiples ramas elif y else
(prueba "condicional if-elif-else"
        "let n = 0 in if >(n, 0) then \"positivo\" elif <(n, 0) then \"negativo\" else \"cero\" end end"
        "cero")

;; 5 verificacion de error cuando la condicion del if no es booleana
(prueba-rechazo "if con prueba no booleana"
                "if 1 then 2 else 3 end")

;; 6 ciclo while con mutacion en el almacen
(prueba "ciclo while acumulador"
        "let i = ref(5), acc = ref(0) in begin while >(deref(i), 0) do begin set acc := +(deref(acc), deref(i)); set i := -(deref(i), 1) end end; deref(acc) end end"
        "15")

;; 7 primitivas aritmeticas
(prueba "primitivas aritmeticas"
        "+(*(3, 4), -(/(20, 3), %(10, 3)))"
        "17")

;; 8 verificacion de error en division por cero
(prueba-rechazo "error division por cero"
                "/(10, 0)")

;; 9 primitivas relacionales y logicas (>, <, >=, <=, ==, !=, and, or, not)
(prueba "primitivas relacionales y booleanas"
        "and(and(>=(5, 5), <=(3, 4)), or(==(1, 2), and(!=(1, 2), not(false))))"
        "true")

;; 10 primtivas de cadenas, conversion y print (concat, length, to-string, to-number)
(prueba "primitivas de cadenas y conversion"
        "let s = concat(\"Edad: \", to-string(+(to-number(\"20\"), 5))) in length(s) end"
        "8")

;; 11 procedimientos (proc), aplicacion (apply) y clausuras con alcance lexico
(prueba "clausura y alcance lexico"
        "let factor = 10 in let escalar = proc (v: int) *(v, factor) end in let factor = 1000 in apply escalar (5) end end end"
        "50")

;; 12 paso de referencias como argumentos a procedimientos
(prueba "paso de referencia a proc"
        "let celda = ref(10), duplicar = proc (r: ref(int)) set r := *(deref(r), 2) end in begin apply duplicar (celda); apply duplicar (celda); deref(celda) end end"
        "40")

;; 13 recursion simple con letrec (factorial)
(prueba "letrec factorial"
        "letrec int fact (n: int) = if ==(n, 0) then 1 else *(n, apply fact (-(n, 1))) end in apply fact (5) end"
        "120")

;; 14 recursion mutua con letrec (par e impar)
(prueba "letrec recursion mutua"
        "letrec bool par (n: int) = if ==(n, 0) then true else apply impar (-(n, 1)) end bool impar (n: int) = if ==(n, 0) then false else apply par (-(n, 1)) end in apply par (6) end"
        "true")

;; 15 comentarios de linea y de bloque ignorados por el scanner
(prueba "comentarios linea y bloque"
        "#| comentario de bloque |# let x = 10 // comentario de linea\n in +(x, 5) end"
        "15")

;; Pruebas de ida y vuelta para el unparser (unparse + scan&parse) 

(ida-y-vuelta "unparse 1: literales texto y char" "begin \"hola\"; 'z'; 3.14; true; false; unit end")
(ida-y-vuelta "unparse 2: let multiple" "let a = 1, b = 2 in +(a, b) end")
(ida-y-vuelta "unparse 3: ref deref y set" "let r = ref(10) in begin set r := 20; deref(r) end end")
(ida-y-vuelta "unparse 4: condicional con elif" "if >(x, 0) then 1 elif <(x, 0) then -1 else 0 end")
(ida-y-vuelta "unparse 5: ciclo while" "while <(deref(i), 10) do set i := +(deref(i), 1) end")
(ida-y-vuelta "unparse 6: primitivas aritmeticas" "+(-(10, 5), *(2, /(8, %(5, 3))))")
(ida-y-vuelta "unparse 7: primitivas logicas y relacionales" "or(and(==(a, b), !=(c, d)), not(>=(x, <=(y, z))))")
(ida-y-vuelta "unparse 8: primitivas cadenas y print" "print(concat(to-string(length(\"abc\")), to-string(to-number(\"99\"))))")
(ida-y-vuelta "unparse 9: proc con tipos complejos y apply" "let f = proc (x: int, g: (int -> bool), r: ref(float)) apply g(x) end in unit end")
(ida-y-vuelta "unparse 10: letrec simple" "letrec int fact (n: int) = if ==(n, 0) then 1 else *(n, apply fact(-(n, 1))) end in apply fact(5) end")
(ida-y-vuelta "unparse 11: letrec mutuo" "letrec bool es-par (n: int) = apply es-impar(-(n, 1)) bool es-impar (n: int) = apply es-par(-(n, 1)) in apply es-par(4) end")
(ida-y-vuelta "unparse 12: bloque atomic y abort" "atomic begin set x := 1; abort(\"fallo\") end onfail (msg) print(msg) end")
(ida-y-vuelta "unparse 13: declaracion record y new" "record Cuenta { titular: string, saldo: ref(int) } new Cuenta { titular = \"Ana\", saldo = ref(100) }")
(ida-y-vuelta "unparse 14: acceso a campo field" "record Par { a: int, b: int } let p = new Par { a = 1, b = 2 } in field(p, a) end")
(ida-y-vuelta "unparse 15: programa completo combinado" "record Item { cant: ref(int) } let it = new Item { cant = ref(5) } in atomic set field(it, cant) := 0 onfail (e) -1 end end")


;;; Segunda entrega: registros (record, new, field)
(eopl:printf "~%== Segunda entrega: registros ==~%")

;; indica si "parte" aparece dentro de "texto"
(define contiene?
  (lambda (texto parte)
    (let ((n (string-length texto))
          (m (string-length parte)))
      (letrec ((desde
                (lambda (i)
                  (cond
                    ((> (+ i m) n) #f)
                    ((string=? (substring texto i (+ i m)) parte) #t)
                    (else (desde (+ i 1)))))))
        (desde 0)))))

;; corre el programa saltandose el chequeador, para alcanzar los errores
;; que el interprete detecta por su cuenta
(define correr-sin-chequeo
  (lambda (texto)
    (let ((pgm (scan&parse texto)))
      (cases programa pgm
        (un-programa (registros cuerpo)
          (begin
            (inicializar-almacen!)
            (registrar-declaraciones! registros)
            (valor->texto (value-of cuerpo (crear-ambiente-vacio)))))))))

;; el interprete aborta con un mensaje que contiene el fragmento dado
(define prueba-error-dinamico
  (lambda (etiqueta texto fragmento)
    (let ((r (with-handlers ((exn:fail? (lambda (e) (string-append "ERROR: " (exn-message e)))))
               (correr-sin-chequeo texto))))
      (if (and (empieza-con-error? r) (contiene? r fragmento))
          (begin (set! pasadas (+ pasadas 1))
                 (eopl:printf "  ok    ~a  [~a]~%" etiqueta r))
          (begin (set! fallidas (+ fallidas 1))
                 (eopl:printf "  FALLA ~a: se esperaba un error con ~s y llego ~s~%"
                              etiqueta fragmento r))))))

;; construccion y acceso
(prueba "registro: campos en distinto orden"
        "record Par { a: int, b: int } let p = new Par { b = 2, a = 1 } in field(p, a) end"
        "1")
(prueba "registro: campo string"
        "record Persona { nombre: string, edad: int } let p = new Persona { nombre = \"Ana\", edad = 30 } in field(p, nombre) end"
        "Ana")
(prueba "registro: celda mutable en un campo"
        "record Caja { v: ref(int) } let c = new Caja { v = ref(1) } in begin set field(c, v) := 5; deref(field(c, v)) end end"
        "5")
(prueba "registro: dos nombres, la misma celda"
        "record Caja { v: ref(int) } let c = new Caja { v = ref(1) } in let d = c in begin set field(d, v) := 9; deref(field(c, v)) end end end"
        "9")
(prueba "registro: pasado a un procedimiento"
        "record Caja { v: ref(int) } let c = new Caja { v = ref(3) }, leer = proc (x: Caja) deref(field(x, v)) end in apply leer (c) end"
        "3")
(prueba "registro: dos declaraciones"
        "record A { x: int } record B { y: int } let a = new A { x = 1 }, b = new B { y = 2 } in +(field(a, x), field(b, y)) end"
        "3")
(prueba "registro: anidado"
        "record Punto { x: int, y: int } record Linea { a: Punto, b: Punto } let l = new Linea { a = new Punto { x = 1, y = 2 }, b = new Punto { x = 3, y = 4 } } in field(field(l, b), y) end"
        "4")

;; rechazos (los atrapa el chequeador antes de evaluar)
(prueba-rechazo "registro: field de campo inexistente"
                "record Par { a: int, b: int } let p = new Par { a = 1, b = 2 } in field(p, c) end")
(prueba-rechazo "registro: new con un campo que falta"
                "record Par { a: int, b: int } new Par { a = 1 }")
(prueba-rechazo "registro: new con un campo que sobra"
                "record Par { a: int, b: int } new Par { a = 1, b = 2, c = 3 }")
(prueba-rechazo "registro: new con campo de tipo equivocado"
                "record Par { a: int, b: int } new Par { a = 1, b = \"x\" }")
(prueba-rechazo "registro: new de un registro no declarado"
                "new Fantasma { a = 1 }")
(prueba-rechazo "registro: field sobre un entero"
                "field(5, a)")
(prueba-rechazo "registro: campo repetido en new"
                "record Par { a: int, b: int } new Par { a = 1, a = 2 }")

;; errores que detecta el interprete (sin pasar por el chequeador)
(prueba-error-dinamico "registro (dinamico): falta un campo"
                       "record Par { a: int, b: int } new Par { a = 1 }"
                       "Falta el campo")
(prueba-error-dinamico "registro (dinamico): sobra un campo"
                       "record Par { a: int, b: int } new Par { a = 1, b = 2, c = 3 }"
                       "no existe en el registro")
(prueba-error-dinamico "registro (dinamico): campo repetido"
                       "record Par { a: int, b: int } new Par { a = 1, b = 2, a = 3 }"
                       "repetidos")
(prueba-error-dinamico "registro (dinamico): field inexistente"
                       "record Par { a: int, b: int } let p = new Par { a = 1, b = 2 } in field(p, c) end"
                       "no existe en el registro")
(prueba-error-dinamico "registro (dinamico): registro no declarado"
                       "new Fantasma { a = 1 }"
                       "no esta declarado")
(prueba-error-dinamico "registro (dinamico): field sobre un no registro"
                       "field(5, a)"
                       "requiere un registro")


;;; to-string y to-number segun el enunciado del profesor
(eopl:printf "~%== to-string y to-number ==~%")
(prueba "to-number devuelve un entero"
        "+(to-number(\"20\"), 5)"
        "25")
(prueba "to-number con negativo"
        "to-number(\"-7\")"
        "-7")
(prueba-rechazo "to-number de una cadena decimal falla al ejecutar"
                "to-number(\"3.14\")")
(prueba-rechazo "to-number de una cadena no numerica falla al ejecutar"
                "to-number(\"hola\")")
(prueba-rechazo "to-number exige argumento string (chequeador)"
                "to-number(5)")
(prueba "to-string acepta una referencia"
        "to-string(ref(1))"
        "<referencia>")
(prueba "to-string acepta un procedimiento"
        "to-string(proc (x: int) x end)"
        "<procedimiento>")
(prueba "to-string acepta un registro"
        "record Par { a: int, b: int } to-string(new Par { a = 1, b = 2 })"
        "<registro Par>")
(prueba "to-string de un booleano"
        "to-string(true)"
        "true")


;;; Segunda entrega: casos limite del nucleo
(eopl:printf "~%== Segunda entrega: casos limite del nucleo ==~%")

;; division flotante y modulo por cero
(prueba "limite: division flotante"
        "/(7.0, 2.0)"
        "3.5")
(prueba-rechazo "limite: modulo por cero"
                "%(10, 0)")


;;; Segunda entrega: transacciones
(eopl:printf "~%== Segunda entrega: transacciones ==~%")

;; transacciones exitosas y abortadas
(prueba "transaccion: confirmacion devuelve el valor del cuerpo"
        "let a = ref(10), b = ref(20) in atomic begin set a := 30; set b := +(deref(a), deref(b)); deref(b) end onfail (m) -1 end end"
        "50")
(prueba "transaccion: lectura tentativa, reversion y mensaje en onfail"
        "let x = ref(10) in atomic begin set x := 42; if ==(deref(x), 42) then abort(\"vio 42\") else 0 end end onfail (m) if ==(m, \"vio 42\") then deref(x) else -1 end end end"
        "10")
(prueba "transaccion: descarte de celda creada con ref al abortar"
        "let a = ref(1) in begin atomic let tmp = ref(10) in begin set a := 99; abort(\"descartar\") end end onfail (m) unit end; ref(77) end end"
        "<ref 1>")

;; transacciones anidadas
(prueba "anidada: hija aborta y padre conserva sus cambios"
        "let a = ref(1), b = ref(2) in begin atomic begin set a := 10; atomic begin set b := 99; abort(\"fallo hija\") end onfail (m) unit end; set b := +(deref(b), 5) end onfail (m) unit end; +(deref(a), deref(b)) end end"
        "17")
(prueba "anidada: abort en onfail de la hija lo atrapa la padre"
        "let a = ref(1), b = ref(2) in atomic begin set a := 50; atomic begin set b := 80; abort(\"hija\") end onfail (m) abort(concat(\"escalado: \", m)) end; set a := 999; 0 end onfail (m) if ==(m, \"escalado: hija\") then +(deref(a), deref(b)) else -1 end end end"
        "3")
(prueba "anidada: hija confirma y padre aborta revierte todo"
        "let a = ref(1), b = ref(2) in begin atomic begin set a := 10; atomic begin set b := 20; unit end onfail (m) unit end; abort(\"fallo padre\") end onfail (m) unit end; +(deref(a), deref(b)) end end"
        "3")

;; abort fuera de bloque atomic
(prueba-rechazo "transaccion: abort fuera de atomic"
                "abort(\"sin bloque\")")


;;; Segunda entrega: chequeo de tipos
(eopl:printf "~%== Segunda entrega: chequeo de tipos ==~%")

;; inferencia y verificacion con prueba-tipo
(prueba-tipo "tipos: expresion aritmetica entera"
             "+(10, *(2, 3))"
             "int")
(prueba-tipo "tipos: referencia a entero"
             "ref(10)"
             "ref(int)")
(prueba-tipo "tipos: procedimiento con varios parametros"
             "proc (x: int, f: bool) if f then to-string(x) else \"no\" end end"
             "(int, bool -> string)")
(prueba-tipo "tipos: bloque atomic con abort"
             "let x = ref(10) in atomic if <(deref(x), 0) then abort(\"negativo\") else deref(x) end onfail (m) -1 end end"
             "int")
(prueba-tipo "tipos: registro declarado"
             "record Cuenta { titular: string, saldo: ref(int) } new Cuenta { titular = \"Ana\", saldo = ref(100) }"
             "Cuenta")

;; programas mal tipados (rechazados antes de evaluar)
(prueba-rechazo "mal tipado: condicion de while no booleana"
                "while \"si\" do unit end")
(prueba-rechazo "mal tipado: ramas de if con tipos incompatibles"
                "if true then 1 else \"uno\" end")
(prueba-rechazo "mal tipado: set con valor de tipo incompatible"
                "let b = ref(true) in set b := 1 end")
(prueba-rechazo "mal tipado: deref sobre valor que no es referencia"
                "deref(5)")
(prueba-rechazo "mal tipado: atomic con cuerpo y manejador de distinto tipo"
                "atomic 10 onfail (m) \"fallo\" end")
(prueba-rechazo "mal tipado: rechazo estatico antes de evaluar division por cero"
                "begin /(1, 0); +(true, 1) end")

;;; Resumen

(eopl:printf "~%==========================================~%")
(eopl:printf "  pasadas ~s, fallidas ~s~%" pasadas fallidas)
(eopl:printf "==========================================~%")