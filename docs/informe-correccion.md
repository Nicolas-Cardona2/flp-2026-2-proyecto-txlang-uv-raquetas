# Informe de corrección — Proyecto final: TxLang-UV

**Curso:** Fundamentos de Interpretación y Compilación de Lenguajes de Programación — Universidad del Valle, Sede Tuluá.

**Integrantes del grupo:**

| Nombre | Código | Correo institucional |
|--------|--------|----------------------|
| Santiago Serrano Morales | 2477006 | serrano.santiago@correounivalle.edu.co |
| Nicolás Cardona García | 2477349 | nicolas.cardona.garcia@correounivalle.edu.co |
| Laura Sofía Echeverry González | 2477067 | echeverry.laura@correounivalle.edu.co |
| Samuel Esteban Peña Jaramillo | 2477399 | samuel.pena@correounivalle.edu.co |

**Contenido:** [1. Marco formal](#1-marco-formal) · [2. Funciones analizadas](#2-funciones-analizadas) · [3. Propiedades adicionales](#3-propiedades-adicionales) · [4. Referencias](#4-referencias)

---

## 1. Marco formal

### 1.1 Corrección de programas recursivos

Sea $f : A \to B$ una función y $A$ un conjunto definido recursivamente. Sea $P_f$ un programa recursivo en Racket que pretende calcular $f$. Decimos que $P_f$ es correcto con respecto a su especificación si se cumple:

$$
\forall a \in A \,:\, P_f(a) = f(a)
$$

La estrategia de demostración es la **inducción estructural** sobre $A$:

- **Caso base:** para cada valor básico $a_0 \in A$ se verifica $P_f(a_0) = f(a_0)$.
- **Caso inductivo:** asumiendo la **hipótesis de inducción** $P_f(a') = f(a')$ para las subestructuras $a'$ que forman $a$, se demuestra $P_f(a) = f(a)$.

### 1.2 Corrección de programas iterativos

Para un programa iterativo se formalizan:

- Un estado $s$ con componentes relevantes.
- Un estado inicial $s_0$.
- Un estado final reconocido por un predicado $\texttt{es-final?}(s)$.
- Una **invariante** $\mathrm{Inv}(s)$ que se mantiene entre pasos.
- Una transformación $\mathrm{transformar}(s)$.

La corrección se argumenta demostrando:

1. $\mathrm{Inv}(s_0)$ se cumple al inicio.
2. $\mathrm{Inv}(s) \land \lnot\,\texttt{es-final?}(s) \Rightarrow \mathrm{Inv}(\mathrm{transformar}(s))$.
3. $\mathrm{Inv}(s) \land \texttt{es-final?}(s) \Rightarrow \mathrm{respuesta}(s) = f(\mathrm{entrada})$.
4. El proceso termina (se argumenta una función de cota estrictamente decreciente sobre $\mathbb{N}$).

---

## 2. Funciones analizadas

### 2.1 Corrección de `unparse` (`src/unparse.rkt`)

- **Tipo:** `unparse : programa -> string` (apoyada por `unparse-registro`, `unparse-tipo`, `unparse-exp` y `unparse-primitiva`).
- **Pre-condición:** `prog` es un AST válido construido por `scan&parse`.
- **Post-condición:** produce una cadena $s$ en sintaxis concreta tal que $\mathrm{parse}(s) = \mathrm{prog}$, donde $\mathrm{parse}$ es `scan&parse`.

```racket
(define unparse
  (lambda (prog)
    (cases programa prog
      (un-programa (registros exp)
        (let ([texto-regs (unir-con (map unparse-registro registros) " ")])
          (if (string=? texto-regs "")
              (unparse-exp exp)
              (string-append texto-regs " " (unparse-exp exp))))))))
```

- **Inducción estructural (casos base):** cada nodo hoja (`lit-exp`, `flotante-exp`, `cadena-exp`, `caracter-exp`, `true-exp`, `false-exp`, `unit-exp`, `var-exp`, tipos básicos y primitivas) emite el lexema exacto esperado por `especificacion-lexica`. En `cadena-exp` y `caracter-exp` se retorna el valor directo porque SLLGEN conserva las comillas delimitadoras en el token.
- **Inducción estructural (casos inductivos):** asumiendo por hipótesis de inducción que toda subexpresión y subtipo se reconstruyen correctamente, cada constructor compuesto inserta sus palabras clave y delimitadores (`let ... in ... end`, `proc (...) ... end`, `atomic ... onfail (...) ... end`, `new ... { ... }`, `field(..., ...)`), uniendo listas con `unir-con` y el separador gramatical exacto (`,` o `;`). Al no existir ambigüedad LL(1), `scan&parse` reconstruye el mismo árbol.
- **Terminación:** la medida $\mu(t)$ = cantidad de nodos de $t$ pertenece a $\mathbb{N}$, decrece estrictamente en cada llamada recursiva y está acotada inferiormente por $0$.

---

### 2.2 Corrección de ambientes y `letrec` (`src/ambiente.rkt`)

- **Tipo:** `buscar-ambiente : ambiente x symbol -> valor-expresado`.
- **Pre-condición:** `amb` satisface `ambiente?` e `identificador` es un símbolo.
- **Post-condición:** devuelve el valor de la ligadura más reciente de `identificador` en `amb` (construyendo al vuelo la clausura recursiva si está en `ambiente-recursivo`), o levanta `eopl:error` si no está definido.

```racket
(define buscar-ambiente
  (lambda (amb identificador)
    (cases ambiente amb
      (ambiente-vacio ()
        (eopl:error 'buscar-ambiente "Identificador no definido: ~s" identificador))
      (ambiente-extendido (variables valores ambiente-anterior)
        (buscar-en-listas variables valores identificador ambiente-anterior))
      (ambiente-recursivo (nombres parametros cuerpos ambiente-anterior)
        (buscar-recursivo nombres parametros cuerpos identificador amb)))))
```

- **Caso base (`ambiente-vacio`):** no existen ligaduras y la función levanta `eopl:error`.
- **Caso `ambiente-extendido` y `let`:** `buscar-en-listas` recorre en paralelo `variables` y `valores` (de igual longitud por `extender-ambiente`). Si halla `identificador`, retorna su valor garantizando *shadowing*; si no, delega en `ambiente-anterior` por hipótesis de inducción. En `let-exp` (`src/interprete.rkt`), todas las expresiones derechas se evalúan con `map` sobre el ambiente exterior antes de extenderlo, de modo que las ligaduras de un mismo `let` no se ven entre sí.
- **Caso `ambiente-recursivo` (`letrec`):** `buscar-recursivo` busca `identificador` en `nombres` y, al encontrarlo, construye `(procedimiento-val (car parametros) (car cuerpos) amb)` capturando el propio `amb` recursivo. Así toda función declarada en el `letrec` ve su propio nombre y el de sus compañeras (recursión mutua); si no coincide, continúa en `ambiente-anterior`. Para evitar ciclos de carga entre `src/ambiente.rkt` y `src/valores.rkt`, el campo del ambiente de definición en `procedimiento-val` usa `(lambda (ambiente) #t)` como predicado y la validación recae en `extender-ambiente` al aplicar.
- **Terminación:** decrece lexicográficamente el par (profundidad de `amb`, longitud de la lista de nombres) en $\mathbb{N} \times \mathbb{N}$.

**Comparación con EOPL**

| Decisión | TxLang-UV | EOPL |
|----------|-----------|------|
| Representación del ambiente | `define-datatype` con `cases` (sec. 2.2): permite inspeccionar marcos y separa los módulos | Procedimental: cierres opacos |
| Qué liga el ambiente | Identificadores directamente a **valores**; las variables nunca se reasignan (valores denotados = valores expresados) | Identificadores a **referencias** ocultas (sec. 4.2) |

---

### 2.3 Corrección del almacén y operaciones transaccionales (`src/almacen.rkt`)

- **Tipo:** `nuevo-ref : valor -> integer`, `obtener-ref : integer -> valor`, `asignar-ref! : integer x valor -> void`, `abrir-transaccion!`, `confirmar-transaccion!` y `revertir-transaccion! : -> void`.
- **Pre-condición:** `almacen-global` almacena $\sigma = [v_0, \ldots, v_{n-1}]$ y `pila-transacciones` apila marcos `una-transaccion(tamano, registro)`; para leer o escribir, $0 \le \mathrm{posicion} \lt |\sigma|$.
- **Post-condición:** `nuevo-ref` agrega al final y retorna la nueva posición; `obtener-ref` y `asignar-ref!` acceden solo en rango (o levantan `eopl:error`); `asignar-ref!` registra la primera escritura de celdas previas en la transacción activa; `confirmar-transaccion!` propaga entradas nuevas al padre; `revertir-transaccion!` restaura el almacén y descarta celdas nuevas.

```racket
(define registrar-escritura!
  (lambda (posicion anterior)
    (if (null? pila-transacciones)
        #t
        (cases transaccion (car pila-transacciones)
          (una-transaccion (tamano registro)
            (if (or (>= posicion tamano) (registrada? posicion registro))
                #t
                (set! pila-transacciones
                      (cons (una-transaccion tamano (cons (cons posicion anterior) registro))
                            (cdr pila-transacciones)))))))))
```

- **Inducción en `reemplazar-posicion` y `primeros-n`:** por inducción sobre `posicion`, `reemplazar-posicion` sustituye únicamente la celda solicitada preservando la longitud y el resto de posiciones. Por inducción sobre `n`, `primeros-n` retorna el prefijo exacto de longitud `n`, descartando los índices $\ge n$.
- **Diario y control transaccional:** `abrir-transaccion!` apila `(una-transaccion (length almacen-global) '())`. Antes de cada escritura, `registrar-escritura!` omite posiciones $\ge$ `tamano` (creadas dentro del bloque) y posiciones ya presentes en `registrada?`, guardando así una única vez el valor de entrada, con las entradas más recientes primero. `revertir-transaccion!` desapila el marco, aplica `restaurar-registro!` de cabeza a cola y trunca con `primeros-n`. `confirmar-transaccion!` desapila la transacción y, si existe padre, fusiona las entradas pertinentes con `agregar-nuevas`.
- **Terminación:** cada auxiliar recursiva (`reemplazar-posicion`, `primeros-n`, `registrada?`, `restaurar-registro!`, `agregar-nuevas`) decrece en $1$ una medida natural (`posicion`, `n` o longitud de `registro`).

**Contraste con el paso de parámetros (EOPL, sec. 4.3)**

| Modelo | Qué recibe el procedimiento | ¿Se ve el cambio afuera? |
|--------|-----------------------------|--------------------------|
| Paso por valor (EOPL) | Una copia del valor | No |
| Paso por referencia implícito (EOPL) | La ubicación oculta del identificador; exige una regla especial | Sí |
| Referencias explícitas (TxLang-UV) | El valor del argumento; si es `ref(T)`, la **misma posición** de `almacen-global` | Sí, sin sintaxis adicional |

En TxLang-UV `apply` siempre pasa por valor, pero como `referencia-val` es un valor de primera clase, pasar una celda entrega la misma posición y permite mutación compartida.

---

### 2.4 Corrección de primitivas y flujo de control en `value-of` (`src/interprete.rkt`)

- **Tipo:** `evaluar-primitiva : primitiva x (list-of expresion) x ambiente -> valor-expresado`; cláusulas `if-exp` y `while-exp` de `value-of`.
- **Pre-condición:** operandos bien tipados y en aridad correcta (garantizado por el chequeador, que corre antes).
- **Post-condición:** calcula el valor especificado o levanta `eopl:error` ante división por cero o prueba no booleana.

```racket
(div-prim ()
  (let ([n1 (valor-a-numero (car valores))] [n2 (valor-a-numero (cadr valores))])
    (if (= n2 0)
        (eopl:error 'evaluar-primitiva "Division por cero")
        (if (and (exact? n1) (exact? n2))
            (entero-val (quotient n1 n2))
            (flotante-val (/ n1 n2))))))
```

- **Primitivas numéricas (`+`, `-`, `*`, `/`, `%`):** `valor-a-numero` acepta `entero-val` y `flotante-val`. Si ambos operandos son exactos, `+`, `-` y `*` producen `entero-val` y `/` aplica división entera truncada con `quotient`; con algún flotante producen `flotante-val` usando `/` real. `%` exige enteros exactos (`exact?` e `integer?`) y usa `remainder`. Tanto `/` como `%` verifican `(= n2 0)` antes de operar y reportan `eopl:error`. Como el chequeador de tipos rechaza la mezcla de `int` y `float` en las operaciones aritméticas (ver sección 2.6), el caso mixto del evaluador solo es alcanzable al llamar a `value-of` directamente, sin pasar por `interpretar`.
- **Primitivas relacionales y booleanas (casos límite):** `>`, `<`, `>=`, `<=` comparan números y retornan `booleano-val`. `==` y `!=` comparan por variante (`=` entre enteros y flotantes, `string=?` en cadenas y caracteres, `eq?` en booleanos y `#t` para dos `unit-val`); como caso límite real de `src/interprete.rkt`, comparar referencias, procedimientos o registros cae en `else` (`#f` para `==`, `#t` para `!=`). `and`, `or` y `not` exigen `booleano-val` y **evalúan estrictamente todos sus argumentos** con `map`, sin cortocircuito.
- **Cadenas, conversión y `print`:** el scanner incluye las comillas en `cadena` y `caracter`; `value-of` las retira con `(substring s 1 (- (string-length s) 1))` al construir `cadena-val` y `caracter-val`. Sobre ese contenido operan `concat`, `length`, `to-string` (acepta cualquier `valor-expresado`) y `to-number` (solo acepta cadenas de enteros exactos, fallando en decimales o texto inválido). `print` escribe con `display` y retorna `(unit-val)`: es un efecto externo irreversible porque no vive en `almacen-global`.
- **Flujo de control (`if`/`elif`/`else` y `while`):** `if-exp` y `evaluar-elif` exigen `booleano-val` explícitamente y levantan `eopl:error` si reciben otro tipo, sin delegar en el condicional de Racket. En `while-exp`, el estado iterativo es el almacén $\sigma$: mientras `condicion` evalúe a `(booleano-val #t)` se ejecuta `cuerpo`; cuando evalúa a `(booleano-val #f)`, retorna `(unit-val)`.
- **Terminación:** `evaluar-primitiva` y `evaluar-elif` terminan si sus subexpresiones terminan; en `evaluar-elif` decrece la lista de ramas. No se puede demostrar terminación general de `while-exp`: un ciclo puede ejecutarse indefinidamente. La propiedad demostrable es condicional: si la evaluación del ciclo termina porque la condición llega a ser falsa, el resultado es `unit-val`; si el cuerpo aborta o no termina, el ciclo tampoco retorna normalmente.

---

### 2.5 Corrección de transacciones y registros en `value-of` (`src/interprete.rkt`)

- **Tipo:** cláusulas `atomic-exp`, `abort-exp`, `new-exp` y `field-exp` de `value-of`.
- **Pre-condición:** las declaraciones `record` fueron cargadas en `registros-global` mediante `registrar-declaraciones!` (invocado en `interpretar` de `src/interfaz.rkt`).
- **Post-condición:** `atomic-exp` confirma o revierte según el resultado de `cuerpo`; `abort-exp` aborta la transacción activa o falla fuera de `atomic`; `new-exp` y `field-exp` construyen y consultan `registro-val` validando campos.

```mermaid
flowchart TD
    A["abrir-transaccion!"] --> B["evaluar el cuerpo"]
    B -->|"termina bien"| C["confirmar-transaccion!"]
    B -->|"abort con mensaje"| D["revertir-transaccion!"]
    C --> E["el bloque vale lo que valió el cuerpo"]
    D --> F["evaluar el manejador con m = mensaje"]
    F --> G["el bloque vale lo que valió el manejador"]
```

```racket
(atomic-exp (cuerpo identificador manejador)
  (begin
    (abrir-transaccion!)
    (let ([resultado (with-handlers ([aborto-txlang? (lambda (senal) senal)])
                       (value-of cuerpo ambiente))])
      (if (aborto-txlang? resultado)
          (begin
            (revertir-transaccion!)
            (value-of manejador
                      (extender-ambiente (list identificador)
                                         (list (cadena-val (mensaje-del-aborto resultado)))
                                         ambiente)))
          (begin (confirmar-transaccion!) resultado)))))
```

- **Señal propia de aborto:** `abort-exp` verifica `(transaccion-activa?)`; si es `#f`, levanta `eopl:error` deteniendo el programa. Si es `#t`, lanza `(list 'aborto-txlang mensaje)` con `raise`. Como `with-handlers` filtra solo `aborto-txlang?`, un `eopl:error` normal (como división por cero) nunca se confunde con un aborto transaccional y detiene el programa entero.
- **Anidamiento y manejador:** `manejador` se evalúa después de `revertir-transaccion!` y fuera del `with-handlers` local. Por ello, si el `onfail` de una hija ejecuta `abort`, la señal es atrapada automáticamente por el `with-handlers` del padre.
- **Registros (`record`, `new`, `field`):** `new-exp` busca la declaración con `buscar-declaracion`, valida mediante `verificar-campos` que no falte ningún campo, no sobre ninguno y no haya repetidos, y ordena los valores evaluados según el orden declarado en `registro-val`. `field-exp` exige `registro-val` y busca el campo con `valor-de-campo`, levantando `eopl:error` si no existe. El registro es inmutable; solo los campos de tipo `ref(T)` alojan memoria mutable.
- **Terminación:** `verificar-campos` y `valor-de-campo` recorren listas finitas de campos; `atomic-exp` evalúa `cuerpo` una vez y `manejador` a lo sumo una vez, terminando si sus subexpresiones terminan.

---

### 2.6 Corrección del chequeador de tipos (`src/tipos.rkt`)

- **Tipo:** `tipo-expresion : expresion x ambiente-tipos -> tipo | 'tipo-abort`, `chequear-programa : programa -> tipo | 'tipo-abort` y `tipo-del-programa : string -> string`.
- **Pre-condición:** `pgm` es un AST válido; `extender-ambiente-registros` carga previamente todas las declaraciones `record` en `ambiente-tipos`.
- **Post-condición:** devuelve el tipo del programa (formateado con `unparse-tipo` en `tipo-del-programa`) sin evaluar expresiones ni tocar el almacén, o rechaza con `eopl:error` antes de `value-of`.

#### El tipo $\bot$ de `abort`

`abort(E)` no devuelve el control, por lo que el enunciado lo declara compatible con cualquier tipo esperado. El chequeador lo representa con el símbolo interno `tipo-abort`, que en las reglas se escribe $\bot$. La función central de compatibilidad es:

```racket
(define tipos-compatibles?
  (lambda (esperado encontrado)
    (or (eq? encontrado tipo-abort)
        (equal? esperado encontrado))))
```

Por tanto,
$\mathrm{compatible}(t_{\mathrm{esp}},t_{\mathrm{enc}})
\iff t_{\mathrm{enc}}=\bot \lor t_{\mathrm{esp}}=t_{\mathrm{enc}}$.
Esta función permite que una expresión que aborta satisfaga una posición donde se espera cualquier tipo. No hace compatibles dos tipos ordinarios distintos ni resuelve por sí sola la compatibilidad de procedimientos con retorno especial.

La propagación de $\bot$ se completa en cada constructor mediante comprobaciones explícitas. En `let`, `begin`, `ref`, `deref`, `set`, `apply`, `new`, `field` y las primitivas se revisan los operandos y se retorna `tipo-abort` cuando corresponde. En `atomic`, si el cuerpo principal aborta, el tipo del bloque es el del manejador; si el manejador aborta, el resultado es el tipo del cuerpo principal; si ambos retornan, deben tener el mismo tipo.

**Ramas de `if`.** La función `unificar-ramas` ignora una rama cuyo tipo sea `tipo-abort`; si ambas ramas abortan, el resultado también es `tipo-abort`. Si la condición principal del `if` aborta, la expresión completa se marca como `tipo-abort`.

**Procedimientos que siempre abortan.** Como `proc-tipo` requiere un tipo del AST, el retorno de un procedimiento cuyo cuerpo tiene tipo `tipo-abort` se representa con el marcador interno `tipo-retorno-abort`, definido como un `registro-tipo` de nombre `#retorno-abort`. Al aplicar directamente ese procedimiento, el chequeador devuelve `tipo-abort`. Sin embargo, `tipos-compatibles?` no considera equivalentes ese marcador y un tipo de retorno ordinario. Por eso, pasar ese procedimiento como argumento donde se espera otro tipo de procedimiento puede ser rechazado aunque su cuerpo nunca retorne.

**Limitación detectada en las condiciones `elif`.** En el código entregado, `revisar-elif` utiliza `tipos-compatibles?` para validar que la condición sea booleana. Como `tipo-abort` es compatible con cualquier tipo esperado, una condición `elif` que aborta supera esa comprobación, pero la función continúa revisando el cuerpo de esa rama y las siguientes. No propaga inmediatamente `tipo-abort`. Por tanto, la propagación de `abort` en condiciones `elif` no queda completamente implementada en esta versión. Para afirmar cumplimiento total de esta regla, debe ajustarse `revisar-elif` y probarse el caso de una condición `elif` que aborta.

#### Reglas formales de tipado

Notación: $\Gamma \vdash e : t$ se lee «en el ambiente de tipos $\Gamma$, la expresión $e$ tiene tipo $t$».

**Literales, variables y `let`**

$$
\frac{}{\Gamma \vdash n : \mathrm{int}} \qquad
\frac{}{\Gamma \vdash f : \mathrm{float}} \qquad
\frac{}{\Gamma \vdash s : \mathrm{string}} \qquad
\frac{}{\Gamma \vdash c : \mathrm{char}} \qquad
\frac{}{\Gamma \vdash \mathtt{true}, \mathtt{false} : \mathrm{bool}} \qquad
\frac{}{\Gamma \vdash \mathtt{unit} : \mathrm{unit}}
$$

$$
\frac{\Gamma(x) = t}{\Gamma \vdash x : t} \qquad
\frac{\Gamma \vdash e_i : t_i \;\; (1 \le i \le k) \qquad \Gamma[x_1 : t_1, \ldots, x_k : t_k] \vdash e : t}{\Gamma \vdash \mathtt{let}\; x_1 = e_1, \ldots, x_k = e_k \;\mathtt{in}\; e \;\mathtt{end} : t}
$$

Si algún $t_i = \bot$, el `let` completo tiene tipo $\bot$ (propagación).

**Primitivas aritméticas.** Los dos operandos deben tener **el mismo** tipo numérico y el resultado conserva ese tipo. La mezcla de `int` con `float` se rechaza con el mensaje «requiere operandos del mismo tipo numerico».

$$
\frac{\Gamma \vdash e_1 : t \qquad \Gamma \vdash e_2 : t \qquad t \in \lbrace \mathrm{int}, \mathrm{float} \rbrace \qquad \mathrm{op} \in \lbrace +, -, \ast, / \rbrace}{\Gamma \vdash \mathrm{op}(e_1, e_2) : t} \qquad
\frac{\Gamma \vdash e_1 : \mathrm{int} \qquad \Gamma \vdash e_2 : \mathrm{int}}{\Gamma \vdash \%(e_1, e_2) : \mathrm{int}}
$$

Entre enteros, `/` es la división entera (`quotient`) y `%` solo acepta enteros.

**Primitivas relacionales y booleanas**

$$
\frac{\Gamma \vdash e_1 : t_1 \qquad \Gamma \vdash e_2 : t_2 \qquad t_1, t_2 \in \lbrace \mathrm{int}, \mathrm{float} \rbrace}{\Gamma \vdash \mathrm{op}(e_1, e_2) : \mathrm{bool}} \quad (\mathrm{op} \in \lbrace \lt, \gt, \leq, \geq \rbrace)
$$

$$
\frac{\Gamma \vdash e_1 : t_1 \qquad \Gamma \vdash e_2 : t_2 \qquad t_1 = t_2 \;\lor\; t_1, t_2 \in \lbrace \mathrm{int}, \mathrm{float} \rbrace}{\Gamma \vdash \mathrm{op}(e_1, e_2) : \mathrm{bool}} \quad (\mathrm{op} \in \lbrace ==, != \rbrace)
$$

$$
\frac{\Gamma \vdash e_1 : \mathrm{bool} \qquad \Gamma \vdash e_2 : \mathrm{bool}}{\Gamma \vdash \mathtt{and}(e_1, e_2),\; \mathtt{or}(e_1, e_2) : \mathrm{bool}} \qquad
\frac{\Gamma \vdash e : \mathrm{bool}}{\Gamma \vdash \mathtt{not}(e) : \mathrm{bool}}
$$

*Decisión de diseño:* el enunciado exige «el mismo tipo numérico» solo para las primitivas aritméticas. Las comparaciones de orden (y la igualdad entre números) admiten un `int` y un `float`, porque el evaluador compara el valor numérico sin pérdida.

**Cadenas, conversión y `print`**

$$
\frac{\Gamma \vdash e_1 : \mathrm{string} \qquad \Gamma \vdash e_2 : \mathrm{string}}{\Gamma \vdash \mathtt{concat}(e_1, e_2) : \mathrm{string}} \qquad
\frac{\Gamma \vdash e : \mathrm{string}}{\Gamma \vdash \mathtt{length}(e) : \mathrm{int}} \qquad
\frac{\Gamma \vdash e : \mathrm{string}}{\Gamma \vdash \mathtt{to\text{-}number}(e) : \mathrm{int}}
$$

$$
\frac{\Gamma \vdash e : t}{\Gamma \vdash \mathtt{to\text{-}string}(e) : \mathrm{string}} \qquad
\frac{\Gamma \vdash e : t}{\Gamma \vdash \mathtt{print}(e) : \mathrm{unit}}
$$

**Secuencia, condicional y ciclo**

$$
\frac{\Gamma \vdash e_1 : t_1 \quad \cdots \quad \Gamma \vdash e_k : t_k \quad (t_1=\bot \lor \cdots \lor t_{k-1}=\bot \lor t_k=\bot)}
{\Gamma \vdash \mathtt{begin}; e_1; \ldots; e_k ;\mathtt{end} : \bot}
$$

$$
\frac{\Gamma \vdash e_i : t_i \;(1\le i\le k) \quad t_i\ne\bot \;(i\lt k)}
{\Gamma \vdash \mathtt{begin}; e_1; \ldots; e_k ;\mathtt{end} : t_k}
$$

$$
\frac{\Gamma \vdash c : \mathrm{bool} \qquad \Gamma \vdash e : t}{\Gamma \vdash \mathtt{while}\; c \;\mathtt{do}\; e \;\mathtt{end} : \mathrm{unit}}
\qquad
\frac{\Gamma \vdash c : \bot \qquad \Gamma \vdash e : t}{\Gamma \vdash \mathtt{while}\; c \;\mathtt{do}\; e \;\mathtt{end} : \bot}
$$

En el `if`, las ramas de tipo $\bot$ no cuentan para decidir el tipo de retorno: si una rama aborta y la otra retorna, se toma el tipo de la rama que retorna; si ambas abortan, el resultado es $\bot$. Si la condición principal aborta, el resultado completo es $\bot$. La condición de un `elif` que aborta presenta la limitación indicada en la subsección anterior.

**Referencias**

$$
\frac{\Gamma \vdash e : t}{\Gamma \vdash \mathtt{ref}(e) : \mathtt{ref}(t)} \qquad
\frac{\Gamma \vdash e : \mathtt{ref}(t)}{\Gamma \vdash \mathtt{deref}(e) : t} \qquad
\frac{\Gamma \vdash e_1 : \mathtt{ref}(t) \qquad \Gamma \vdash e_2 : t}{\Gamma \vdash \mathtt{set}\; e_1 := e_2 : \mathrm{unit}}
$$

**Procedimientos y recursión**

$$
\frac{\Gamma[x_1 : t_1, \ldots, x_k : t_k] \vdash e : t}{\Gamma \vdash \mathtt{proc}(x_1 : t_1, \ldots, x_k : t_k)\; e \;\mathtt{end} : (t_1, \ldots, t_k \to t)} \qquad
\frac{\Gamma \vdash e_0 : (t_1, \ldots, t_k \to t) \qquad \Gamma \vdash e_i : t_i}{\Gamma \vdash \mathtt{apply}\; e_0(e_1, \ldots, e_k) : t}
$$

$$
\frac{\Gamma' = \Gamma[f_j : (\vec{t}_j \to r_j)] \qquad \Gamma'[\vec{x}_j : \vec{t}_j] \vdash b_j : r_j \qquad \Gamma' \vdash e : t}{\Gamma \vdash \mathtt{letrec}\; \lbrace r_j\; f_j(\vec{x}_j : \vec{t}_j) = b_j \rbrace^{+} \;\mathtt{in}\; e \;\mathtt{end} : t}
$$

El tipo declarado de cada $f_j$ entra en $\Gamma'$ **antes** de chequear los cuerpos $b_j$, lo que permite la llamada recursiva y la recursión mutua.

**Transacciones**

$$
\frac{\Gamma \vdash e_1 : t_1 \qquad \Gamma[m : \mathrm{string}] \vdash e_2 : t_2 \qquad
(t_1=\bot \land t=t_2) \lor (t_2=\bot \land t=t_1) \lor (t_1=t_2=t)}
{\Gamma \vdash \mathtt{atomic}\; e_1 \;\mathtt{onfail}(m)\; e_2 \;\mathtt{end} : t}
$$

donde $t$ es $t_2$ si $t_1 = \bot$, y es $t_1$ en los demás casos. Para `abort`:

$$
\frac{\Gamma \vdash e : \mathrm{string}}{\Gamma \vdash \mathtt{abort}(e) : \bot}
$$

**Registros**

$$
\frac{\Gamma(R) = \lbrace c_i : t_i \rbrace_{i=1}^{n} \qquad \lbrace c'_j \rbrace_{j=1}^{n} = \lbrace c_i \rbrace_{i=1}^{n} \text{ sin repetidos} \qquad \Gamma \vdash e_j : t_{c'_j}}{\Gamma \vdash \mathtt{new}\; R \lbrace c'_1 = e_1, \ldots, c'_n = e_n \rbrace : R} \qquad
\frac{\Gamma \vdash e : R \qquad (c : t) \in \Gamma(R)}{\Gamma \vdash \mathtt{field}(e, c) : t}
$$

#### Código representativo

```racket
(atomic-exp (expresion-principal nombre-error expresion-manejadora)
  (let ((tipo-principal (tipo-expresion expresion-principal amb)))
    (let ((ambiente-manejador
           (ambiente-tipos-extendido nombre-error (string-tipo) amb)))
      (let ((tipo-manejador
             (tipo-expresion expresion-manejadora ambiente-manejador)))
        (cond
          [(eq? tipo-principal tipo-abort) tipo-manejador]
          [(eq? tipo-manejador tipo-abort) tipo-principal]
          [(equal? tipo-principal tipo-manejador) tipo-principal]
          [else
           (eopl:error 'tipo-expresion
             "atomic esperaba tipo ~s en el manejador, se encontro ~s"
             tipo-principal tipo-manejador)])))))
```

```racket
(define revisar-operacion-binaria
  (lambda (argumentos amb nombre solo-enteros?)
    ...
    (cond
      ((and (tipos-compatibles? (int-tipo) a) (tipos-compatibles? (int-tipo) b))
       (if (or (eq? a tipo-abort) (eq? b tipo-abort)) tipo-abort (int-tipo)))
      ((and (not solo-enteros?)
            (tipos-compatibles? (float-tipo) a) (tipos-compatibles? (float-tipo) b))
       (if (or (eq? a tipo-abort) (eq? b tipo-abort)) tipo-abort (float-tipo)))
      (solo-enteros?
       (eopl:error 'tipo-expresion "la operacion ~s requiere enteros" nombre))
      (else
       (eopl:error 'tipo-expresion
         "la operacion ~s requiere operandos del mismo tipo numerico" nombre)))))
```

#### Limitación conocida

Un procedimiento cuyo cuerpo siempre aborta tiene tipo $\vec{t} \to $\vec{t} \to \texttt{\#retorno-abort}$. Ese tipo no es compatible con un parámetro declarado como $(\vec{t} \to r)$, así que pasarlo como argumento a otra función se rechaza. Aplicarlo directamente, guardarlo en un `let` o usarlo dentro de un `atomic` sí funciona. Si se necesita pasarlo como argumento, se declara con `letrec` indicando el tipo de retorno deseado.

#### Corrección y terminación

Por inducción estructural sobre `expresion`, cada cláusula de `tipo-expresion` verifica exactamente las premisas de su regla y reporta `eopl:error` ante el primer desajuste. Como toda llamada recursiva desciende a subexpresiones estrictamente menores del AST (los cuerpos de `proc` y `letrec` se chequean una sola vez, sin seguir las llamadas), el tamaño del árbol decrece en $\mathbb{N}$ y el chequeo siempre termina.

---

## 3. Propiedades adicionales

### 3.1 Invariante del almacén

Sea $\sigma = [v_0, \ldots, v_{n-1}]$ el estado de `almacen-global` y $R(\sigma)$ el conjunto de referencias activas creadas por `nuevo-ref` y no descartadas por reversión. El invariante $\mathrm{Inv}_{\sigma}$ establece:

$$
\begin{aligned}
\text{(1)}\;& \forall \ell \in R(\sigma) \,:\, 0 \le \ell \lt |\sigma|. \\
\text{(2)}\;& \sigma' = \texttt{asignar-ref!}(\sigma, \ell, v) \implies \sigma'(\ell) = v \;\land\; \forall \ell' \neq \ell \,:\, \sigma'(\ell') = \sigma(\ell'). \\
\text{(3)}\;& |\sigma'| > |\sigma| \implies \text{se ejecutó } \texttt{nuevo-ref};\\
\text{(4)}\;& \texttt{revertir-transaccion!} \text{ deja } |\sigma'|=n_0 \le |\sigma|. \\
\text{(5)}\;& \ell \lt 0 \lor \ell \ge |\sigma| \implies \texttt{obtener-ref}(\ell) \text{ levanta } \texttt{eopl:error} \text{ sin modificar } \sigma.
\end{aligned}
$$

En (4), $n_0$ es el `tamano` guardado en la transacción que se revierte.

- **Inicialización:** `inicializar-almacen!` establece $\sigma_0 = [\,]$ y $R(\sigma_0) = \varnothing$, cumpliendo $\mathrm{Inv}_{\sigma}$ vacuamente.
- **Mantenimiento:** `nuevo-ref` anexa al final incrementando $|\sigma|$ en $1$ sin alterar posiciones previas; `obtener-ref` no modifica $\sigma$ y protege el rango con `(and (integer? pos) (>= pos 0) (< pos (length almacen-global)))`; `asignar-ref!` valida el rango y llama a `reemplazar-posicion`, que por inducción sobre la posición actualiza únicamente $\ell$ manteniendo $|\sigma'| = |\sigma|$; finalmente `revertir-transaccion!` solo recorta con `primeros-n` las celdas creadas dentro del bloque abortado, que no pueden escapar como referencias válidas. $\square$

---

### 3.2 Invariante de la transacción

**Teorema (reversión).** Sea $\sigma_0$ el almacén al entrar a un bloque `atomic`, con $n_0 = |\sigma_0|$. Si el cuerpo ejecuta cualquier secuencia de escrituras y reservas y luego aborta, `revertir-transaccion!` deja el almacén **idéntico** a $\sigma_0$.

`abrir-transaccion!` apila `una-transaccion(n_0, [])`. Tras $k \ge 0$ operaciones del cuerpo, sea $\sigma_k$ el almacén y $R_k$ el registro de la transacción: una lista de pares $(p \cdot v)$ de posición y valor anterior. Sea $\mathrm{dom}(R_k)$ el conjunto de sus posiciones. El invariante es:

$$
\mathrm{Inv}_{\mathrm{tx}}(k) \equiv
\begin{cases}
\text{(a)} & |\sigma_k| \ge n_0 \\
\text{(b)} & \forall (p \cdot v) \in R_k \,:\, p \lt n_0 \;\land\; v = \sigma_0(p) \\
\text{(c)} & \text{las posiciones de } R_k \text{ son todas distintas} \\
\text{(d)} & \forall p \lt n_0 \,:\, p \notin \mathrm{dom}(R_k) \implies \sigma_k(p) = \sigma_0(p)
\end{cases}
$$

#### Demostración

**Caso base ($k = 0$).** Al abrir, $R_0 = [\,]$ y $\sigma_0$ no ha cambiado: (a), (b) y (c) se cumplen y (d) vale trivialmente.

**Paso inductivo ($k \to k+1$).** Se asume $\mathrm{Inv}_{\mathrm{tx}}(k)$ y se analiza la operación $k+1$:

| Operación | Efecto sobre $R$ | Por qué se mantiene el invariante |
|-----------|------------------|-----------------------------------|
| `nuevo-ref` | ninguno | Agrega una posición $\ge n_0$: aumenta $\lvert\sigma\rvert$, no toca celdas $\lt n_0$ |
| `asignar-ref! p w`, con $p \ge n_0$ | ninguno (`(>= posicion tamano)`) | No cambia ninguna celda $\lt n_0$ |
| `asignar-ref! p w`, con $p \lt n_0$ y $p \in \mathrm{dom}(R_k)$ | ninguno (`registrada?` es `#t`) | La entrada original $(p \cdot \sigma_0(p))$ sigue intacta |
| `asignar-ref! p w`, con $p \lt n_0$ y $p \notin \mathrm{dom}(R_k)$ | antepone $(p \cdot \sigma_k(p))$ | Por (d), $\sigma_k(p) = \sigma_0(p)$, así que se guarda el valor de entrada; $p$ pasa a estar en $\mathrm{dom}$ y sigue siendo única |

En los cuatro casos se cumplen (a)–(d) para $k+1$.

**Reversión.** `revertir-transaccion!` desapila el marco, ejecuta `restaurar-registro!` y trunca con `(primeros-n almacen-global n_0)`:

1. Para cada $(p \cdot v) \in R_k$, `restaurar-registro!` escribe $\sigma(p) \leftarrow v = \sigma_0(p)$, por (b). Por (c) no hay dos entradas para la misma celda, así que el orden de restauración no altera el resultado (el enunciado pide orden inverso al de las escrituras y el registro, con las entradas más recientes primero, lo respeta).
2. Las posiciones $p \lt n_0$ que no están en $\mathrm{dom}(R_k)$ ya valían $\sigma_0(p)$, por (d).
3. `primeros-n` con $n_0$ conserva los índices $0, \ldots, n_0 - 1$ y elimina toda celda con posición $\ge n_0$, es decir, las creadas dentro del bloque. Por (a) la operación es posible.

Por 1 y 2 las primeras $n_0$ celdas coinciden con $\sigma_0$, y por 3 no hay más: $\sigma_{\mathrm{rev}} = \sigma_0$. $\square$

#### Ejemplo de traza

Programa: `let x = ref(0) in begin atomic begin set x := 42; let y = ref(7) in set y := 8 end; abort("fallo") end onfail (m) print(m) end; deref(x) end end`, que imprime `fallo` y devuelve `0`. Entra al bloque con $n_0 = 1$.

| Paso | Almacén $\sigma$ | Registro $R$ | Comentario |
|------|------------------|--------------|------------|
| Al entrar | `[0]` | `[]` | $n_0 = 1$ |
| `set x := 42` | `[42]` | `[(0 . 0)]` | Primera escritura de la celda 0: se guarda su valor anterior |
| `ref(7)` | `[42, 7]` | `[(0 . 0)]` | La celda 1 es nueva ($\ge n_0$): no se registra |
| `set y := 8` | `[42, 8]` | `[(0 . 0)]` | Celda creada adentro: no se registra |
| `abort("fallo")` | | | Se dispara la reversión |
| Tras `restaurar-registro!` | `[0, 8]` | | La celda 0 recupera su valor de entrada |
| Tras `primeros-n` con $n_0 = 1$ | `[0]` | | La celda 1 se descarta: $\sigma_{\mathrm{rev}} = \sigma_0$ |

#### Caso aparte: hija confirmada y padre que luego aborta

Sea el padre abierto con tamaño $n_p$, ya en estado $(\sigma_1, R_p)$, y una hija abierta con tamaño $n_h = |\sigma_1| \ge n_p$ que termina bien en $(\sigma_2, R_h)$. Al confirmar, `confirmar-transaccion!` actualiza el padre con $R_p' = \mathrm{agregar\text{-}nuevas}(R_h, R_p, n_p)$:

```racket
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
```

- Si $p \lt n_p$ ya estaba en $R_p$, `agregar-nuevas` ignora la entrada de $R_h$ y preserva la del padre, que guarda el valor de entrada del padre.
- Si $p \lt n_p$ no estaba en $R_p$ pero sí en $R_h$, entonces por (d) del padre $\sigma_1(p) = \sigma_0(p)$ al abrir la hija. La entrada $(p \cdot \sigma_1(p)) = (p \cdot \sigma_0(p))$ pasa correctamente a $R_p'$.
- Toda celda creada en la hija tiene posición $\ge n_h \ge n_p$: `agregar-nuevas` la omite y, si el padre aborta después, `primeros-n` con $n_p$ la descarta junto con las del padre, restaurando exactamente el almacén de entrada del padre. $\square$

---

### 3.3 Solidez del chequeador de tipos

En el fragmento sin referencias, definimos $v : t$ por variante de `valor-expresado` (`entero-val : int`, `flotante-val : float`, `cadena-val : string`, `caracter-val : char`, `booleano-val : bool`, `unit-val : unit`, `registro-val` con campos concordantes, y `procedimiento-val` preservando tipos de entrada a salida). Decimos que $\rho$ **concuerda** con $\Gamma$ ($\rho \models \Gamma$) cuando:

$$
\mathrm{dom}(\Gamma) \subseteq \mathrm{dom}(\rho) \;\land\; \forall x \in \mathrm{dom}(\Gamma) \,:\, \texttt{buscar-ambiente}(\rho, x) : \texttt{buscar-tipo}(\Gamma, x)
$$

**Lema ($\bot$).** Si $\Gamma \vdash e : \bot$ y $\rho \models \Gamma$, entonces $\texttt{value-of}(e, \rho)$ nunca retorna normalmente: aborta o no termina.

*Idea de la prueba.* Un tipo $\bot$ solo nace en `abort-exp` y se propaga únicamente por formas que evalúan sus operandos de manera estricta (incluidos `and` y `or`, que no hacen cortocircuito). Si un operando de tipo $\bot$ no retorna por hipótesis de inducción, tampoco retorna la expresión que lo contiene. En `if` y `atomic`, una rama $\bot$ se ignora, y el tipo del resultado es el de las ramas que sí retornan. $\square$

**Teorema (solidez).**

$$
\Gamma \vdash e : t \;\land\; t \neq \bot \;\land\; \rho \models \Gamma \implies \texttt{value-of}(e, \rho) : t \quad \text{(si la evaluación termina sin abortar)}
$$

- **Caso aritmético:** la derivación exige $\Gamma \vdash e_1 : t$ y $\Gamma \vdash e_2 : t$ con $t \in \lbrace \mathrm{int}, \mathrm{float} \rbrace$. Por hipótesis de inducción ambos operandos evalúan a valores de tipo $t$; si $t = \mathrm{int}$ ambos son exactos y el resultado de `+`, `-`, `*`, `/` y `%` es un `entero-val`, y si $t = \mathrm{float}$ el resultado es un `flotante-val`. Por eso el chequeador, al rechazar la mezcla de `int` y `float`, coincide con el evaluador.
- **Caso `if-exp`:** la derivación asegura $\Gamma \vdash c : \mathrm{bool}$ y que todas las ramas que retornan tienen tipo $t$. Por hipótesis de inducción, $\texttt{value-of}(c, \rho)$ es `(booleano-val b)`; tanto si $b$ es verdadero como si es falso, la rama seleccionada devuelve un valor de tipo $t$ (o aborta, si es una rama $\bot$, lo que el teorema excluye).
- **Caso `apply-exp`:** la derivación garantiza $\Gamma \vdash e_0 : (t_1, \ldots, t_k \to t_r)$ y $\Gamma \vdash e_i : t_i$ para los $k$ argumentos. Por hipótesis de inducción, $e_0$ evalúa a un `procedimiento-val` de aridad $k$ y cada argumento a $a_i : t_i$; al extender su ambiente de definición se preserva la concordancia y el cuerpo retorna un valor de tipo $t_r$. $\square$

**Extensión con referencias.** Un valor `(referencia-val i)` solo guarda un índice, y su tipo contenido depende de `almacen-global`. Para extender el teorema se añade un **tipado del almacén** $\Sigma$ y una consistencia $\sigma \models \Sigma$, definida por $\forall i \lt |\sigma| : \sigma(i) : \Sigma(i)$. Entonces el almacén resultante $\sigma'$ concuerda con una extensión $\Sigma'$ de $\Sigma$, o regresa a $\Sigma_0$ si se revierte un `atomic` (el invariante de la sección 3.2 garantiza que $\sigma_{\mathrm{rev}} = \sigma_0$).

---

## 4. Referencias

- Friedman, D. P., & Wand, M. *Essentials of Programming Languages*, 3.ª ed., MIT Press, 2008. Secciones 2.2 (ambientes), 3.2–3.4 (clausuras y `letrec`), 4.1–4.3 (almacén, referencias explícitas y paso de parámetros) y 7.1–7.3 (chequeo de tipos).
- Delgado S., C. A. *Proyecto final — Construcción interpretador TxLang-UV*. Enunciado del curso, Universidad del Valle, 2026. Secciones 2, 4.2, 5 y 6.3.
- Implementación del grupo: `src/unparse.rkt`, `src/ambiente.rkt`, `src/almacen.rkt`, `src/valores.rkt`, `src/interprete.rkt`, `src/tipos.rkt` y `src/interfaz.rkt`.
