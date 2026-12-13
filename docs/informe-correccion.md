# Informe de corrección — Proyecto final: TxLang-UV

**Curso:** Fundamentos de Interpretación y Compilación de Lenguajes de Programación — Universidad del Valle, Sede Tuluá.

**Integrantes del grupo:**

| Nombre | Código | Correo institucional |
|--------|--------|----------------------|
| Santiago Serrano Morales | 2477006 | serrano.santiago@correounivalle.edu.co |
| Nicolás Cardona García | 2477349 | nicolas.cardona.garcia@correounivalle.edu.co |
| Laura Sofía Echeverry González | 2477067 | echeverry.laura@correounivalle.edu.co |
| Samuel Esteban Peña Jaramillo | 2477399 | samuel.pena@correounivalle.edu.co |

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
- Un estado final reconocido por un predicado $\text{es-final?}(s)$.
- Una **invariante** $\text{Inv}(s)$ que se mantiene entre pasos.
- Una transformación $\text{transformar}(s)$.

La corrección se argumenta demostrando:

1. $\text{Inv}(s_0)$ se cumple al inicio.
2. $\text{Inv}(s) \,\land\, \lnot\text{es-final?}(s)\Rightarrow \text{Inv}(\text{transformar}(s))$.
3. $\text{Inv}(s) \,\land\, \text{es-final?}(s)\Rightarrow \text{respuesta}(s) = f(\text{entrada})$.
4. El proceso termina (argumentar una función de cota estrictamente decreciente sobre $\mathbb{N}$).

---

## 2. Funciones analizadas

### 2.1 Corrección de `unparse` (`src/unparse.rkt`)

- **Tipo:** `unparse : programa -> string` (apoyada por `unparse-registro`, `unparse-tipo`, `unparse-exp` y `unparse-primitiva`).
- **Pre-condición:** `prog` es un AST válido construido por `scan&parse`.
- **Post-condición:** produce una cadena $s$ en sintaxis concreta tal que $\text{scan\&parse}(s) = \text{prog}$.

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
- **Terminación:** la medida $\mu(t) = \text{cantidad de nodos de } t \in \mathbb{N}$ decrece estrictamente en cada llamada recursiva y está acotada inferiormente por $0$.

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
- **Caso `ambiente-recursivo` (`letrec`):** `buscar-recursivo` busca `identificador` en `nombres` y, al encontrarlo, construye `(procedimiento-val (car parametros) (car cuerpos) amb)` capturando el propio `amb` recursivo. Así toda función declarada en el `letrec` ve su propio nombre y el de sus compañeras (recursión mutua); si no coincide, continúa en `ambiente-anterior`. Para evitar ciclos de carga entre `src/ambiente.rkt` y `src/valores.rkt`, `procedimiento-val` usa `(lambda (ambiente) #t)` y la validación recae en `extender-ambiente` al aplicar.
- **Terminación:** decrece lexicográficamente el par `(profundidad de amb, longitud de lista de nombres)` en $\mathbb{N} \times \mathbb{N}$.
- **Comparación con EOPL:**
  - **Representación `define-datatype` vs. procedimental (EOPL, secc. 2.2):** `define-datatype` permite inspeccionar marcos con `cases` y mantiene clara la separación modular frente a cierres opacos.
  - **Valores denotados directos vs. referencias implícitas (EOPL, secc. 4.2):** en TxLang-UV los valores denotados coinciden con los valores expresados (el ambiente liga identificadores directamente a valores y nunca se reasignan variables), mientras que en EOPL 4.2 el ambiente liga identificadores a referencias ocultas.

---

### 2.3 Corrección del almacén y operaciones transaccionales (`src/almacen.rkt`)

- **Tipo:** `nuevo-ref : valor -> integer`, `obtener-ref : integer -> valor`, `asignar-ref! : integer x valor -> void`, `abrir-transaccion!`, `confirmar-transaccion!` y `revertir-transaccion! : -> void`.
- **Pre-condición:** `almacen-global` almacena $\sigma = [v_0, \ldots, v_{n-1}]$ y `pila-transacciones` apila marcos `una-transaccion(tamano, registro)`; para leer/escribir, $0 \le \text{posicion} < |\sigma|$.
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

- **Inducción en `reemplazar-posicion` y `primeros-n`:** por inducción sobre `posicion`, `reemplazar-posicion` sustituye únicamente la celda solicitada preservando la longitud y el resto de posiciones. Por inducción sobre `n`, `primeros-n` retorna el prefijo exacto de longitud `n`, descartando índices $\ge n$.
- **Diario y control transaccional:** `abrir-transaccion!` apila `(una-transaccion (length almacen-global) '())`. Antes de cada escritura, `registrar-escritura!` omite posiciones $\ge \text{tamano}$ (creadas dentro del bloque) y posiciones ya presentes en `registrada?`, guardando así una única vez el valor de entrada en orden inverso. `revertir-transaccion!` desapila el marco, aplica `restaurar-registro!` de cabeza a cola y trunca con `primeros-n`. `confirmar-transaccion!` desapila la transacción y, si existe padre, fusiona las entradas pertinentes con `agregar-nuevas`.
- **Terminación:** cada auxiliar recursiva (`reemplazar-posicion`, `primeros-n`, `registrada?`, `restaurar-registro!`, `agregar-nuevas`) decrece en $1$ una medida natural (`posicion`, `n` o longitud de `registro`).
- **Contraste con el paso de parámetros (EOPL, secc. 4.3):**
  - **Paso por valor (EOPL 4.3):** el procedimiento recibe una copia del valor y sus cambios locales no se ven afuera.
  - **Paso por referencia implícito (EOPL 4.3):** exige una regla especial que pasa la ubicación oculta de un identificador.
  - **Referencias explícitas en TxLang-UV:** `apply` pasa argumentos por valor, pero como `referencia-val` es un valor de primera clase, pasar una celda `ref(T)` entrega la misma posición de `almacen-global` y permite mutación compartida sin sintaxis adicional.

---

### 2.4 Corrección de primitivas y flujo de control en `value-of` (`src/interprete.rkt`)

- **Tipo:** `evaluar-primitiva : primitiva x (list-of expresion) x ambiente -> valor-expresado`; cláusulas `if-exp` y `while-exp` de `value-of`.
- **Pre-condición:** operandos bien tipados y en aridad correcta.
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

- **Primitivas numéricas (`+`, `-`, `*`, `/`, `%`):** `valor-a-numero` acepta `entero-val` y `flotante-val`. Si ambos operandos son exactos, `+`, `-` y `*` producen `entero-val` y `/` aplica división entera truncada con `quotient`; con algún flotante producen `flotante-val` usando `/` real. `%` exige enteros exactos (`exact?` e `integer?`) y usa `remainder`. Tanto `/` como `%` verifican `(= n2 0)` antes de operar y reportan `eopl:error`.
- **Primitivas relacionales y booleanas (casos límite):** `>`, `<`, `>=`, `<=` comparan números y retornan `booleano-val`. `==` y `!=` comparan por variante (`=` entre enteros/flotantes, `string=?` en cadenas y caracteres, `eq?` en booleanos y `#t` para dos `unit-val`); como caso límite real de `src/interprete.rkt`, comparar referencias, procedimientos o registros cae en `else` (`#f` para `==`, `#t` para `!=`). `and`, `or` y `not` exigen `booleano-val` y evalúan estrictamente todos sus argumentos con `map` (sin cortocircuito).
- **Cadenas, conversión y `print`:** el scanner incluye las comillas en `cadena` y `caracter`; `value-of` las retira con `(substring s 1 (- (string-length s) 1))` al construir `cadena-val` y `caracter-val`. Sobre ese contenido operan `concat`, `length`, `to-string` (acepta cualquier `valor-expresado`) y `to-number` (solo acepta cadenas de enteros exactos, fallando en decimales o texto inválido). `print` escribe con `display` y retorna `(unit-val)`: es un efecto externo irreversible porque no vive en `almacen-global`.
- **Flujo de control (`if`/`elif`/`else` y `while`):** `if-exp` y `evaluar-elif` exigen `booleano-val` explícitamente y levantan `eopl:error` si reciben otro tipo, sin delegar en el condicional de Racket. En `while-exp`, el estado iterativo es el almacén $\sigma$: mientras `condicion` evalúe a `(booleano-val #t)` se ejecuta `cuerpo`; cuando evalúa a `(booleano-val #f)`, retorna `(unit-val)`.
- **Terminación:** `evaluar-primitiva` y `evaluar-elif` terminan sobre subexpresiones terminantes (en `evaluar-elif` decrece la lista de ramas); `while-exp` termina cuando `cuerpo` hace decrecer una cota natural asociada a su condición sobre el almacén.

---

### 2.5 Corrección de transacciones y registros en `value-of` (`src/interprete.rkt`)

- **Tipo:** cláusulas `atomic-exp`, `abort-exp`, `new-exp` y `field-exp` de `value-of`.
- **Pre-condición:** las declaraciones `record` fueron cargadas en `registros-global` mediante `registrar-declaraciones!` (invocado en `interpretar` de `src/interfaz.rkt`).
- **Post-condición:** `atomic-exp` confirma o revierte según el resultado de `cuerpo`; `abort-exp` aborta la transacción activa o falla fuera de `atomic`; `new-exp` y `field-exp` construyen y consultan `registro-val` validando campos.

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

- **Tipo:** `tipo-expresion : expresion x ambiente-tipos -> tipo | 'tipo-abort`, `chequear-programa : programa -> tipo` y `tipo-del-programa : string -> string`.
- **Pre-condición:** `pgm` es un AST válido; `extender-ambiente-registros` carga previamente todas las declaraciones `record` en `ambiente-tipos`.
- **Post-condición:** devuelve el tipo del programa (formateado con `unparse-tipo` en `tipo-del-programa`) sin evaluar expresiones ni tocar el almacén, o rechaza con `eopl:error` antes de `value-of`.

**Reglas formales de tipado ($\Gamma \vdash e : t$):**

- **Literales y `unit`:** $\Gamma \vdash n : \mathrm{int}$, $\Gamma \vdash f : \mathrm{float}$, $\Gamma \vdash s : \mathrm{string}$, $\Gamma \vdash c : \mathrm{char}$, $\Gamma \vdash \mathrm{true}/\mathrm{false} : \mathrm{bool}$, $\Gamma \vdash \mathrm{unit} : \mathrm{unit}$.
- **Variables:** si $\Gamma(x) = t$, entonces $\Gamma \vdash x : t$.
- **Ligaduras `let`:** si $\Gamma \vdash e_i : t_i$ ($1 \le i \le k$) y $\Gamma[x_1:t_1,\ldots,x_k:t_k] \vdash e : t$, entonces $\Gamma \vdash \mathrm{let}\; x_1 = e_1, \ldots, x_k = e_k \;\mathrm{in}\; e \;\mathrm{end} : t$.
- **Primitivas aritméticas y `%`:** para `+`, `-`, `*`, `/`, si $\Gamma \vdash e_1 : t_1$ y $\Gamma \vdash e_2 : t_2$ con $t_1, t_2 \in \{\mathrm{int}, \mathrm{float}\}$, entonces $\Gamma \vdash \mathrm{op}(e_1, e_2) : t_r$ (donde $t_r = \mathrm{float}$ si alguno es $\mathrm{float}$ y $\mathrm{int}$ si ambos son $\mathrm{int}$). Para `%`, se exige $\Gamma \vdash e_1 : \mathrm{int}$ y $\Gamma \vdash e_2 : \mathrm{int}$, con resultado $\mathrm{int}$.
- **Primitivas relacionales y booleanas:** $<, >, \le, \ge$ exigen operandos numéricos y devuelven $\mathrm{bool}$; $==, !=$ aceptan operandos del mismo tipo o ambos numéricos y devuelven $\mathrm{bool}$; `and`, `or` y `not` exigen y devuelven $\mathrm{bool}$.
- **Cadenas, conversión y `print`:** `concat` exige dos `string` y devuelve `string`; `length` y `to-number` exigen `string` y devuelven `int`; `to-string` acepta cualquier tipo y devuelve `string`; `print` acepta cualquier tipo y devuelve `unit`.
- **Secuencia `begin`:** si $\Gamma \vdash e_i : t_i$ para $1 \le i \le k$, entonces $\Gamma \vdash \mathrm{begin}\; e_1; \ldots; e_k \;\mathrm{end} : t_k$.
- **Condicional `if`/`elif`/`else` y ciclo `while`:** en `if`, todas las pruebas deben tener tipo $\mathrm{bool}$ y todas las ramas el mismo tipo $t$ (o $\bot$ si abortan), dando tipo $t$. En `while`, la condición debe ser $\mathrm{bool}$ y el ciclo tiene tipo $\mathrm{unit}$.
- **Referencias (`ref`, `deref`, `set`):**

$$
\frac{\Gamma \vdash e : t}{\Gamma \vdash \mathrm{ref}(e) : \mathrm{ref}(t)} \qquad
\frac{\Gamma \vdash e : \mathrm{ref}(t)}{\Gamma \vdash \mathrm{deref}(e) : t} \qquad
\frac{\Gamma \vdash e_1 : \mathrm{ref}(t) \quad \Gamma \vdash e_2 : t}{\Gamma \vdash \mathrm{set}\; e_1 := e_2 : \mathrm{unit}}
$$

- **Procedimientos (`proc`, `apply`) y recursión (`letrec`):**

$$
\frac{\Gamma[x_1:t_1,\ldots,x_k:t_k] \vdash e : t}{\Gamma \vdash \mathrm{proc}(x_1:t_1,\ldots,x_k:t_k)\; e \;\mathrm{end} : (t_1,\ldots,t_k \to t)} \qquad
\frac{\Gamma \vdash e_0 : (t_1,\ldots,t_k \to t) \quad \Gamma \vdash e_i : t_i}{\Gamma \vdash \mathrm{apply}\; e_0(e_1,\ldots,e_k) : t}
$$

$$
\frac{\Gamma' = \Gamma[f_j : (\vec{t}_j \to r_j)] \quad \Gamma'[\vec{x}_j : \vec{t}_j] \vdash b_j : r_j \quad \Gamma' \vdash e : t}{\Gamma \vdash \mathrm{letrec}\; \{r_j\; f_j(\vec{x}_j:\vec{t}_j) = b_j\}^+ \;\mathrm{in}\; e \;\mathrm{end} : t}
$$

- **Transacciones (`atomic`, `abort`):**

$$
\frac{\Gamma \vdash e_1 : t \text{ (o }\bot\text{)} \quad \Gamma[m:\mathrm{string}] \vdash e_2 : t \text{ (o }\bot\text{)}}{\Gamma \vdash \mathrm{atomic}\; e_1 \;\mathrm{onfail}(m)\; e_2 \;\mathrm{end} : t} \qquad
\frac{\Gamma \vdash e : \mathrm{string}}{\Gamma \vdash \mathrm{abort}(e) : \bot}
$$

- **Registros (`record`, `new`, `field`):**

$$
\frac{\Gamma(R) = \{c_i : t_i\} \quad \{c'_j\} = \{c_i\} \text{ sin repetidos} \quad \Gamma \vdash e_j : t_{c'_j}}{\Gamma \vdash \mathrm{new}\; R\{c'_1 = e_1, \ldots\} : R} \qquad
\frac{\Gamma \vdash e : R \quad (c : t) \in \Gamma(R)}{\Gamma \vdash \mathrm{field}(e, c) : t}
$$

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

- **Detalles fieles de implementación:** el tipo inferior $\bot$ de `abort-exp` se implementa con el símbolo interno `tipo-abort`, aceptado como compatible con cualquier tipo en `if-exp` y `atomic-exp`. Además, `revisar-operacion-binaria` y `revisar-comparacion` permiten combinar `int` y `float` (promoviendo a `float-tipo`), en coherencia con `evaluar-primitiva`.
- **Corrección y terminación:** por inducción estructural sobre `expresion`, cada cláusula de `tipo-expresion` verifica exactamente las premisas de su regla y reporta `eopl:error` ante el primer desajuste. Como toda llamada recursiva desciende a subexpresiones estrictamente menores del AST (sin ejecutar ciclos ni cuerpos de llamadas), el tamaño del árbol decrece en $\mathbb{N}$ y el chequeo siempre termina.

---

## 3. Propiedades adicionales

### 3.1 Invariante del almacén

Sea $\sigma = [v_0, \ldots, v_{n-1}]$ el estado de `almacen-global` y $R(\sigma)$ el conjunto de referencias activas creadas por `nuevo-ref` y no descartadas por reversión. El invariante $\text{Inv}_{\sigma}$ establece:

$$
\begin{aligned}
\text{(1)}\;& \forall \ell \in R(\sigma) \,:\, 0 \le \ell < |\sigma|. \\
\text{(2)}\;& \sigma' = \text{asignar-ref!}(\sigma, \ell, v) \implies \sigma'(\ell) = v \;\land\; \forall \ell' \neq \ell \,:\, \sigma'(\ell') = \sigma(\ell'). \\
\text{(3)}\;& |\sigma'| \neq |\sigma| \iff \text{se ejecuta } \texttt{nuevo-ref}\;(|\sigma'|=|\sigma|+1) \text{ o } \texttt{revertir-transaccion!}\;(|\sigma'|=\text{tamano} \le |\sigma|). \\
\text{(4)}\;& \ell < 0 \lor \ell \ge |\sigma| \implies \texttt{obtener-ref}(\ell) \text{ levanta } \texttt{eopl:error} \text{ sin modificar } \sigma.
\end{aligned}
$$

- **Inicialización:** `inicializar-almacen!` establece $\sigma_0 = []$ y $R(\sigma_0) = \varnothing$, cumpliendo $\text{Inv}_{\sigma}$ vacuamente.
- **Mantenimiento:** `nuevo-ref` anexa al final incrementando $|\sigma|$ en $1$ sin alterar posiciones previas; `obtener-ref` no modifica $\sigma$ y protege el rango con `(and (integer? pos) (>= pos 0) (< pos (length almacen-global)))`; `asignar-ref!` valida el rango y llama a `reemplazar-posicion`, que por inducción sobre la posición actualiza únicamente $\ell$ manteniendo $|\sigma'| = |\sigma|$; finalmente `revertir-transaccion!` solo recorta con `primeros-n` las celdas creadas dentro del bloque abortado, que no pueden escapar como referencias válidas. $\square$

---

### 3.2 Invariante de la transacción

Sea $\sigma_0$ el almacén de longitud $n_0 = |\sigma_0|$ al entrar a un bloque `atomic` (`abrir-transaccion!` apila `una-transaccion(n_0, '())`). Si durante el cuerpo se ejecutan $k \ge 0$ escrituras y $m \ge 0$ reservas alcanzando $(\sigma_k, R_k)$, se cumple:

$$
\text{Inv}_{\text{tx}}(k) \equiv |\sigma_k| \ge n_0 \;\land\; \forall (p \cdot v) \in R_k \,:\, (0 \le p < n_0 \land v = \sigma_0(p) \land \text{única}) \;\land\; \forall p < n_0 \,:\, (p \notin R_k \implies \sigma_k(p) = \sigma_0(p))
$$

y al ejecutar `revertir-transaccion!` se obtiene exactamente $\sigma_{\text{rev}} = \sigma_0$.

- **Caso base ($k = 0$):** al abrir, $R_0 = []$ y $\sigma = \sigma_0$. Cualquier reserva con `nuevo-ref` agrega posiciones $\ge n_0$ sin modificar ninguna celda $p < n_0$ ni $R_0$, cumpliendo $\text{Inv}_{\text{tx}}(0)$.
- **Paso inductivo ($k \to k + 1$):** asumiendo $\text{Inv}_{\text{tx}}(k)$, sea la escritura $k + 1$ `(asignar-ref! p w)`:
  - Si $p \ge n_0$: `(>= p tamano)` evita registrarla; $R_{k+1} = R_k$ y ninguna celda $< n_0$ cambia.
  - Si $p < n_0$ y `(registrada? p R_k)` es `#t`: `registrar-escritura!` conserva intacta la entrada original $(p \cdot \sigma_0(p)) \in R_k$.
  - Si $p < n_0$ y `(registrada? p R_k)` es `#f`: por hipótesis de inducción $\sigma_k(p) = \sigma_0(p)$; `registrar-escritura!` antepone $(p \cdot \sigma_0(p))$ antes de escribir $w$, preservando la unicidad y el valor de entrada.
- **Reversión y descarte de celdas creadas adentro:** `restaurar-registro!` recorre cada par único $(p \cdot \sigma_0(p)) \in R_k$ restaurando $\sigma(p) = \sigma_0(p)$ (en orden inverso al de primeras escrituras); las celdas $< n_0$ ausentes de $R_k$ ya valían $\sigma_0(p)$. Luego `(primeros-n almacen-global n_0)` conserva los índices $0, \ldots, n_0 - 1$ y elimina toda celda con posición $\ge n_0$, dando $\sigma_{\text{rev}} = \sigma_0$.

**Caso aparte — transacción hija confirmada cuyo padre luego aborta:** sea el padre abierto con $(\sigma_0, n_p)$ en estado $(\sigma_1, R_p)$, y una hija abierta con $(\sigma_1, n_h)$ ($n_h = |\sigma_1| \ge n_p$) que termina bien en $(\sigma_2, R_h)$. Al confirmar, `confirmar-transaccion!` actualiza el padre con $R_p' = \text{agregar-nuevas}(R_h, R_p, n_p)$:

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

- Si $p < n_p$ ya estaba en $R_p$, `agregar-nuevas` ignora la entrada de $R_h$ y preserva $(p \cdot \sigma_0(p)) \in R_p'$.
- Si $p < n_p$ no estaba en $R_p$ pero sí en $R_h$, entonces $\sigma_1(p) = \sigma_0(p)$ al abrir la hija, por lo que su entrada $(p \cdot \sigma_1(p)) = (p \cdot \sigma_0(p))$ pasa correctamente a $R_p'$.
- Toda celda creada en la hija tiene posición $\ge n_h \ge n_p$: `agregar-nuevas` la omite y, si el padre aborta después, `(primeros-n almacen-global n_p)` la descarta junto con las del padre, restaurando exactamente $\sigma_0$. $\square$

---

### 3.3 Solidez del chequeador de tipos

En el fragmento sin referencias ni abortos no capturados, definimos $v : t$ por variante de `valor-expresado` (`entero-val : int`, `flotante-val : float`, `cadena-val : string`, `caracter-val : char`, `booleano-val : bool`, `unit-val : unit`, `registro-val` con campos concordantes, y `procedimiento-val` preservando tipos de entrada a salida). Decimos que $\rho$ **concuerda** con $\Gamma$ ($\rho \models \Gamma$) cuando:

$$
\mathrm{dom}(\Gamma) \subseteq \mathrm{dom}(\rho) \;\land\; \forall x \in \mathrm{dom}(\Gamma) \,:\, \text{buscar-ambiente}(\rho, x) : \text{buscar-tipo}(\Gamma, x)
$$

**Teorema (Solidez):**

$$
\Gamma \vdash e : t \;\land\; \rho \models \Gamma \implies \text{value-of}(e, \rho) : t \quad \text{(si la evaluación termina)}
$$

- **Caso `if-exp`:** la derivación asegura $\Gamma \vdash c : \mathrm{bool}$ y que todas las ramas tienen tipo $t$. Por hipótesis de inducción, $\text{value-of}(c, \rho)$ es `(booleano-val b)` (sin error de condición); tanto si $b = \text{\#t}$ como si $b = \text{\#f}$, la rama seleccionada devuelve por hipótesis de inducción un valor de tipo $t$.
- **Caso `apply-exp`:** la derivación garantiza $\Gamma \vdash e_0 : (t_1, \ldots, t_k \to t_r)$ y $\Gamma \vdash e_i : t_i$ para los $k$ argumentos. Por hipótesis de inducción, $e_0$ evalúa a un `procedimiento-val` de aridad $k$ y cada argumento a $a_i : t_i$; al extender su ambiente de definición se preserva la concordancia y el cuerpo retorna un valor de tipo $t_r$. $\square$
- **Extensión con referencias:** al incorporar `ref`, `deref` y `set`, un valor `(referencia-val i)` solo guarda un índice y su tipo contenido depende de `almacen-global`. Para extender el teorema se añade un **tipado del almacén** $\Sigma$ y consistencia $\sigma \models \Sigma$ ($\forall i < |\sigma| : \sigma(i) : \Sigma(i)$), garantizando que el almacén resultante $\sigma'$ concuerda con una extensión $\Sigma'$ (o regresa a $\Sigma_0$ al revertir un `atomic`).

---

## 4. Referencias

- Friedman, D. P., & Wand, M. *Essentials of Programming Languages*, 3.ª ed., MIT Press, 2008. Secciones 2.2 (ambientes), 3.2–3.4 (clausuras y `letrec`), 4.1–4.3 (almacén, referencias explícitas y paso de parámetros) y 7.1–7.3 (chequeo de tipos).
- Delgado S., C. A. *Proyecto final — Construcción interpretador TxLang-UV*. Enunciado del curso, Universidad del Valle, 2026. Secciones 2, 4.2, 5 y 6.3.
- Implementación del grupo: `src/unparse.rkt`, `src/ambiente.rkt`, `src/almacen.rkt`, `src/valores.rkt`, `src/interprete.rkt`, `src/tipos.rkt` y `src/interfaz.rkt`.
