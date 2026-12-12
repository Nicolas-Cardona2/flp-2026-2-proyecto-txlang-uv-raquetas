# Informe de AST — Proyecto final: TxLang-UV

**Curso:** Fundamentos de Interpretación y Compilación de Lenguajes de Programación — Universidad del Valle, Sede Tuluá.

**Integrantes del grupo:**

| Nombre | Código | Correo institucional |
|--------|--------|----------------------|
| Santiago Serrano Morales | 2477006 | serrano.santiago@correounivalle.edu.co |
| Nicolás Cardona García | 2477349 | nicolas.cardona.garcia@correounivalle.edu.co |
| Laura Sofía Echeverry González | 2477067 | echeverry.laura@correounivalle.edu.co |
| Samuel Esteban Peña Jaramillo | 2477399 | samuel.pena@correounivalle.edu.co |

---

## 1. Gramática considerada

La sintaxis se implementa con SLLGEN en `src/sintaxis.rkt`. A partir de `especificacion-lexica` y `especificacion-gramatical`, `sllgen:make-define-datatypes` genera los cinco tipos de datos abstractos del AST (`programa`, `decl-registro`, `tipo`, `expresion` y `primitiva`).

### Especificación léxica

| Token | Patrón en `especificacion-lexica` | Acción | Uso |
|---|---|---|---|
| `espacio` | `(whitespace)` | `skip` | Espacios, tabulaciones y saltos de línea. |
| `comentario-linea` | `("//" (arbno (not #\newline)))` | `skip` | Comentario de línea hasta fin de renglón. |
| `comentario-bloque` | `("#\|" (arbno (not #\|)) "\|#")` | `skip` | Comentario de bloque delimitado por `#\|` y `\|#`. |
| `identificador` | `(letter (arbno (or letter digit "-" "_" "?")))` | `symbol` | Variables, funciones, campos y nombres de registro. |
| `numero` | `(digit (arbno digit))` y con prefijo `"-"` | `number` | Enteros positivos y negativos. |
| `flotante` | `(digit (arbno digit) "." digit (arbno digit))` y con `"-"` | `number` | Números de punto flotante. |
| `cadena` | `("\"" (arbno (not #\")) "\"")` | `string` | Cadenas literales (conservan comillas en el token). |
| `caracter` | `("'" (not #\') "'")` | `string` | Caracteres literales (conservan comillas en el token). |

Las palabras reservadas (`record`, `int`, `float`, `bool`, `string`, `char`, `unit`, `ref`, `true`, `false`, `let`, `in`, `end`, `deref`, `set`, `begin`, `if`, `then`, `elif`, `else`, `while`, `do`, `proc`, `apply`, `letrec`, `atomic`, `onfail`, `abort`, `new`, `field`, `and`, `or`, `not`, `concat`, `length`, `to-string`, `to-number`, `print`) aparecen como literales en la gramática, de modo que SLLGEN las prioriza frente a `identificador`. Como señala el enunciado (sección 2.1), el comentario de bloque no admite `|` adentro porque SLLGEN solo expresa repeticiones de "cualquier carácter menos uno" y no "hasta la primera aparición de la pareja `|#`".

### Gramática BNF y constructores

La notación `{...}*` corresponde a `arbno` y `{...}*(sep)` a `separated-list` en SLLGEN (cero o más elementos; aridades y completitud de campos se validan en `src/tipos.rkt` y `src/interprete.rkt`).

```bnf
<programa> ::= { <decl-registro> }* <expresion>                     un-programa(registros, exp)
<decl-registro> ::= "record" <identificador> "{" { <identificador> ":" <tipo> }*(,) "}"
                                                                    un-registro(nombre, campos, tipos)
<tipo> ::= "int" int-tipo | "float" float-tipo | "bool" bool-tipo | "string" string-tipo
       ::= "char" char-tipo | "unit" unit-tipo | "ref" "(" <tipo> ")" ref-tipo(subtipo)
       ::= "(" { <tipo> }*(,) "->" <tipo> ")"                       proc-tipo(tipos-arg, tipo-ret)
       ::= <identificador>                                          registro-tipo(id)
<expresion> ::= <numero> lit-exp(numero) | <flotante> flotante-exp(numero)
            ::= <cadena> cadena-exp(cadena) | <caracter> caracter-exp(caracter)
            ::= "true" true-exp | "false" false-exp | "unit" unit-exp | <identificador> var-exp(id)
            ::= "let" { <identificador> "=" <expresion> }*(,) "in" <expresion> "end"
                                                                    let-exp(variables, expresiones, cuerpo)
            ::= "ref" "(" <expresion> ")"                           ref-exp(expresion)
            ::= "deref" "(" <expresion> ")"                         deref-exp(expresion)
            ::= "set" <expresion> ":=" <expresion>                  set-exp(exp-ref, exp-val)
            ::= "begin" <expresion> { ";" <expresion> }* "end"      begin-exp(primera-exp, otras-exps)
            ::= "if" <expresion> "then" <expresion> { "elif" <expresion> "then" <expresion> }*
                "else" <expresion> "end"                            if-exp(cond, then, c-elifs, e-elifs, else)
            ::= "while" <expresion> "do" <expresion> "end"          while-exp(condicion, cuerpo)
            ::= <primitiva> "(" { <expresion> }*(,) ")"             prim-exp(operador, argumentos)
            ::= "proc" "(" { <identificador> ":" <tipo> }*(,) ")" <expresion> "end"
                                                                    proc-exp(parametros, tipos, cuerpo)
            ::= "apply" <expresion> "(" { <expresion> }*(,) ")"     apply-exp(exp-proc, argumentos)
            ::= "letrec" { <tipo> <identificador> "(" { <identificador> ":" <tipo> }*(,) ")" "=" <expresion> }*
                "in" <expresion> "end"                              letrec-exp(t-ret, nom, params, t-params, cuerpos, cuerpo)
            ::= "atomic" <expresion> "onfail" "(" <identificador> ")" <expresion> "end"
                                                                    atomic-exp(cuerpo, identificador, manejador)
            ::= "abort" "(" <expresion> ")"                         abort-exp(expresion)
            ::= "new" <identificador> "{" { <identificador> "=" <expresion> }*(,) "}"
                                                                    new-exp(nombre, campos, expresiones)
            ::= "field" "(" <expresion> "," <identificador> ")"     field-exp(expresion, nombre-campo)
<primitiva> ::= "+" suma-prim | "-" resta-prim | "*" mult-prim | "/" div-prim | "%" mod-prim
            ::= ">" mayor-prim | "<" menor-prim | ">=" mayor-igual-prim | "<=" menor-igual-prim
            ::= "==" igual-prim | "!=" diferente-prim | "and" and-prim | "or" or-prim | "not" not-prim
            ::= "concat" concat-prim | "length" length-prim
            ::= "to-string" to-string-prim | "to-number" to-number-prim | "print" print-prim
```

### Decisiones gramaticales

Dos formas sintácticas responden a las limitaciones de un analizador descendente LL(1) de un solo símbolo de anticipación como SLLGEN (enunciado, sección 2.1):

1. **Acceso a campos con `field(e, campo)`:** escribir `<expresion> "." <identificador>` introduciría recursión inmediata por la izquierda, incompatible con el análisis descendente LL(1). Usar el prefijo `field` elimina la recursión por la izquierda.
2. **Construcción de registros con `new`:** sin la palabra clave `new`, `Cuenta { ... }` comenzaría por `<identificador>` igual que `var-exp`, por lo que el parser no podría distinguir ambas producciones con un solo token de anticipación.

Las anotaciones `<tipo>` forman parte del AST (`un-registro`, `proc-exp`, `letrec-exp`): `src/tipos.rkt` las valida y `src/unparse.rkt` las reconstruye, mientras que `value-of` en `src/interprete.rkt` las ignora al evaluar.

---

## 2. Ejemplos de AST

Todo programa procesado por `scan&parse` queda envuelto en una raíz `un-programa(registros, exp)`. Para mantener los árboles compactos, se muestra dicha raíz en el Ejemplo 1 y en los programas con declaraciones `record` (Ejemplos 7 y 9).

### Ejemplo 1 — Ligadura `let` con primitiva aritmética

```text
let x = 3 in +(x, 1) end
```

```mermaid
graph TD
  P["un-programa"] -->|exp| L["let-exp"]
  L -->|variables| V["lista: x"]
  L -->|expresiones| N3["lit-exp: 3"]
  L -->|cuerpo| PR["prim-exp"]
  PR -->|operador| SP["suma-prim"]
  PR -->|arg 1| VX["var-exp: x"]
  PR -->|arg 2| N1["lit-exp: 1"]
```

**Explicación:** `un-programa` recibe la lista vacía de registros y un `let-exp`. El nodo `let-exp` guarda los identificadores `(x)` y sus expresiones iniciales `(lit-exp 3)`, evaluadas en el ambiente exterior. Su cuerpo es un `prim-exp` con `suma-prim` sobre `var-exp: x` y `lit-exp: 1`.

### Ejemplo 2 — Condicional `if` con `elif` y `else`

```text
if >(n, 0) then 1 elif false then 0 else -1 end
```

```mermaid
graph TD
  IF["if-exp"] -->|condicion| GT["prim-exp"]
  GT -->|operador| MP["mayor-prim"]
  GT -->|arg 1| VN["var-exp: n"]
  GT -->|arg 2| N0A["lit-exp: 0"]
  IF -->|then| N1["lit-exp: 1"]
  IF -->|conds-elif| BF["false-exp"]
  IF -->|exps-elif| N0B["lit-exp: 0"]
  IF -->|else| NM1["lit-exp: -1"]
```

**Explicación:** `if-exp` almacena la prueba principal, la rama `then`, las listas paralelas `condiciones-elif` y `expresiones-elif`, y la rama `else` obligatoria. El literal `-1` es reconocido por el scanner como un solo token `numero` dentro de `lit-exp`.

### Ejemplo 3 — Procedimiento `proc` con nodos de tipo y `apply`

```text
proc (f: (int -> bool), x: int) apply f (x) end
```

```mermaid
graph TD
  P["proc-exp"] -->|parametros| PS["lista: f, x"]
  P -->|tipo 1| PT["proc-tipo"]
  PT -->|tipos-arg| TI1["int-tipo"]
  PT -->|tipo-ret| TB["bool-tipo"]
  P -->|tipo 2| TI2["int-tipo"]
  P -->|cuerpo| AP["apply-exp"]
  AP -->|proc| VF["var-exp: f"]
  AP -->|arg 1| VX["var-exp: x"]
```

**Explicación:** `proc-exp` guarda en listas paralelas los parámetros y sus tipos. La anotación `(int -> bool)` produce `proc-tipo` con `int-tipo` y `bool-tipo`. La invocación construye `apply-exp` separando la expresión operador (`var-exp: f`) de su lista de argumentos (`var-exp: x`).

### Ejemplo 4 — Creación de una celda con `ref`

```text
let c = ref(10) in c end
```

```mermaid
graph TD
  L["let-exp"] -->|variables| VS["lista: c"]
  L -->|expresiones| R["ref-exp"]
  R -->|expresion| N10["lit-exp: 10"]
  L -->|cuerpo| VC["var-exp: c"]
```

**Explicación:** `ref-exp` envuelve la expresión inicial `lit-exp: 10`. Al evaluarse, `value-of` reserva una celda en `almacen-global` y liga `c` en el ambiente directamente a la referencia resultante, que devuelve `var-exp: c`.

### Ejemplo 5 — Lectura de una celda con `deref`

```text
+(deref(c), 1)
```

```mermaid
graph TD
  PR["prim-exp"] -->|operador| SP["suma-prim"]
  PR -->|arg 1| DR["deref-exp"]
  DR -->|expresion| VC["var-exp: c"]
  PR -->|arg 2| N1["lit-exp: 1"]
```

**Explicación:** `deref-exp` recibe una subexpresión que debe evaluar a una referencia (`var-exp: c`). Como la lectura retorna el contenido almacenado en la celda, `deref-exp` se compone como argumento directo de `prim-exp`.

### Ejemplo 6 — Escritura con `set` dentro de `begin`

```text
begin set c := 5; deref(c) end
```

```mermaid
graph TD
  BG["begin-exp"] -->|primera-exp| ST["set-exp"]
  ST -->|ref| VC1["var-exp: c"]
  ST -->|valor| N5["lit-exp: 5"]
  BG -->|otras-exps| DR["deref-exp"]
  DR -->|expresion| VC2["var-exp: c"]
```

**Explicación:** `begin-exp` separa `primera-exp` de `otras-exps` para garantizar que la secuencia tenga al menos una expresión. El primer paso es `set-exp` (referencia `var-exp: c` y valor `lit-exp: 5`) y el segundo `deref-exp`, cuyo resultado es el del bloque.

### Ejemplo 7 — Declaración `record` y construcción con `new`

```text
record Par { a: int, b: int }
new Par { b = 2, a = 1 }
```

```mermaid
graph TD
  P["un-programa"] -->|registros| RG["un-registro: Par"]
  RG -->|campos| RC["lista: a, b"]
  RG -->|tipos| RT["lista: int-tipo, int-tipo"]
  P -->|exp| NW["new-exp: Par"]
  NW -->|campos| NC["lista: b, a"]
  NW -->|exp 1| N2["lit-exp: 2"]
  NW -->|exp 2| N1["lit-exp: 1"]
```

**Explicación:** la declaración `record` genera `un-registro` dentro de `un-programa` con sus campos y tipos declarados. El nodo `new-exp` conserva el orden dado en el código fuente (`b`, luego `a`), pues el reordenamiento canónico ocurre al evaluar.

### Ejemplo 8 — Acceso a campo con `field` y `registro-tipo`

```text
proc (p: Par) field(p, a) end
```

```mermaid
graph TD
  P["proc-exp"] -->|parametros| PS["lista: p"]
  P -->|tipos| RT["registro-tipo: Par"]
  P -->|cuerpo| FD["field-exp"]
  FD -->|expresion| VP["var-exp: p"]
  FD -->|nombre-campo| SA["simbolo: a"]
```

**Explicación:** el nombre `Par` del registro actúa como tipo mediante `registro-tipo`. En el cuerpo, `field-exp` recibe la expresión de registro (`var-exp: p`) y el símbolo del campo (`a`), evitando la recursión por la izquierda de la notación con punto.

### Ejemplo 9 — Registro con campo mutable `ref(int)`

```text
record Caja { v: ref(int) }
new Caja { v = ref(10) }
```

```mermaid
graph TD
  P["un-programa"] -->|registros| RG["un-registro: Caja"]
  RG -->|campo| SV1["simbolo: v"]
  RG -->|tipo| RFT["ref-tipo"]
  RFT -->|subtipo| IT["int-tipo"]
  P -->|exp| NW["new-exp: Caja"]
  NW -->|campo| SV2["simbolo: v"]
  NW -->|exp| RF["ref-exp"]
  RF -->|expresion| N10["lit-exp: 10"]
```

**Explicación:** en `un-registro`, el tipo `ref(int)` se construye como `ref-tipo(int-tipo)`. En `new-exp`, la expresión inicial del campo es `ref-exp(lit-exp 10)`: el registro es inmutable y la mutabilidad reside en la celda apuntada por su campo `v`.

### Ejemplo 10 — Bloque `atomic` que confirma

```text
atomic
  begin set x := 5; deref(x) end
onfail (m) -1
end
```

```mermaid
graph TD
  AT["atomic-exp"] -->|cuerpo| BG["begin-exp"]
  BG -->|primera-exp| ST["set-exp"]
  ST -->|ref| VX1["var-exp: x"]
  ST -->|valor| N5["lit-exp: 5"]
  BG -->|otras-exps| DR["deref-exp"]
  DR -->|expresion| VX2["var-exp: x"]
  AT -->|identificador| SM["simbolo: m"]
  AT -->|manejador| NM1["lit-exp: -1"]
```

**Explicación:** `atomic-exp` agrupa tres hijos: el `cuerpo` que corre bajo transacción, el símbolo `identificador` del manejador (`m`, de tipo `string-tipo` en `src/tipos.rkt`) y la expresión `manejador` (`lit-exp: -1`).

### Ejemplo 11 — Bloque `atomic` con `abort`

```text
atomic
  begin set x := 42; abort("fallo") end
onfail (m) print(m)
end
```

```mermaid
graph TD
  AT["atomic-exp"] -->|cuerpo| BG["begin-exp"]
  BG -->|primera-exp| ST["set-exp"]
  ST -->|ref| VX["var-exp: x"]
  ST -->|valor| N42["lit-exp: 42"]
  BG -->|otras-exps| AB["abort-exp"]
  AB -->|expresion| CS["cadena-exp: fallo"]
  AT -->|identificador| SM["simbolo: m"]
  AT -->|manejador| PR["prim-exp"]
  PR -->|operador| PP["print-prim"]
  PR -->|arg 1| VM["var-exp: m"]
```

**Explicación:** `abort-exp` envuelve la expresión de mensaje (`cadena-exp`). Al evaluarse dentro de `atomic-exp`, lanza la señal `aborto-txlang` que revierte el `set-exp`, liga `m` a la cadena `"fallo"` y evalúa `print(m)`.

### Ejemplo 12 — Bloque `atomic` anidado dentro de otro `atomic`

```text
atomic
  begin
    set a := 2;
    atomic abort("hija") onfail (m) unit end
  end
onfail (e) unit
end
```

```mermaid
graph TD
  AT1["atomic-exp (padre)"] -->|cuerpo| BG["begin-exp"]
  BG -->|primera-exp| ST["set-exp"]
  ST -->|ref| VA["var-exp: a"]
  ST -->|valor| N2["lit-exp: 2"]
  BG -->|otras-exps| AT2["atomic-exp (hija)"]
  AT2 -->|cuerpo| AB["abort-exp"]
  AB -->|expresion| CH["cadena-exp: hija"]
  AT2 -->|identificador| SM["simbolo: m"]
  AT2 -->|manejador| U1["unit-exp"]
  AT1 -->|identificador| SE["simbolo: e"]
  AT1 -->|manejador| U2["unit-exp"]
```

**Explicación:** el anidamiento no requiere constructores adicionales en el AST: es un `atomic-exp` dentro del `begin-exp` de otro `atomic-exp`. En ejecución, cada bloque apila su propio marco `una-transaccion` sobre `pila-transacciones` en `src/almacen.rkt`.

---

## 3. Traza de evaluación

### Programa de transacciones anidadas

```text
let a = ref(1), b = ref(1) in
  begin
    atomic
      begin
        set a := 2;
        atomic
          begin set b := 99; abort("hija") end
        onfail (m) unit
        end;
        set b := +(deref(b), 10)
      end
    onfail (e) unit
    end;
    +(deref(a), deref(b))
  end
end
```

### Notación y pasos de $\text{value-of}$

Sea $\rho_0 = \text{ambiente-vacio}()$, $\ell_i = \text{referencia-val}(i)$, $\rho_1 = \text{ambiente-extendido}([a, b],\, [\ell_0, \ell_1],\, \rho_0)$ y $\rho_m = \text{ambiente-extendido}([m],\, [\text{cadena-val}(\text{"hija"})],\, \rho_1)$. Denotamos `almacen-global` como $\sigma$ y `pila-transacciones` como $\tau$, donde $\text{tx}(k, R)$ abrevia `una-transaccion(tamano = k, registro = R)`.

$$
\text{value-of}(P,\, \rho_0) \quad \text{con } \sigma_0 = [],\ \tau_0 = []
$$

| Paso | Expresión / operación | Ambiente | Almacén ($\sigma$) | Pila ($\tau$) | Valor / señal |
|---|---|---|---|---|---|
| 1 | `ref(1)` y `ref(1)` en `let` | $\rho_0$ | $[0 \mapsto 1,\ 1 \mapsto 1]$ | $[]$ | $\ell_0,\ \ell_1$ |
| 2 | Abrir `atomic` padre (`abrir-transaccion!`) | $\rho_1$ | $[0 \mapsto 1,\ 1 \mapsto 1]$ | $[\text{tx}(2, [])]$ | — |
| 3 | `set a := 2` (`asignar-ref!`) | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 1]$ | $[\text{tx}(2, [(0 \cdot 1)])]$ | `unit-val()` |
| 4 | Abrir `atomic` hija (`abrir-transaccion!`) | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 1]$ | $[\text{tx}(2, []),\ \text{tx}(2, [(0 \cdot 1)])]$ | — |
| 5 | `set b := 99` (solo en el marco hija) | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 99]$ | $[\text{tx}(2, [(1 \cdot 1)]),\ \text{tx}(2, [(0 \cdot 1)])]$ | `unit-val()` |
| 6 | `abort("hija")` (`raise`) | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 99]$ | $[\text{tx}(2, [(1 \cdot 1)]),\ \text{tx}(2, [(0 \cdot 1)])]$ | `(aborto-txlang "hija")` |
| 7 | `revertir-transaccion!` en la hija | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 1]$ | $[\text{tx}(2, [(0 \cdot 1)])]$ | — |
| 8 | Manejador hija `unit` en $\rho_m$ | $\rho_m$ | $[0 \mapsto 2,\ 1 \mapsto 1]$ | $[\text{tx}(2, [(0 \cdot 1)])]$ | `unit-val()` |
| 9 | `set b := +(deref(b), 10)` | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 11]$ | $[\text{tx}(2, [(1 \cdot 1), (0 \cdot 1)])]$ | `unit-val()` |
| 10 | `confirmar-transaccion!` en el padre | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 11]$ | $[]$ | `unit-val()` |
| 11 | `+(deref(a), deref(b))` | $\rho_1$ | $[0 \mapsto 2,\ 1 \mapsto 11]$ | $[]$ | `entero-val(13)` |

El aborto de la hija deshizo únicamente su escritura `b := 99` sin tocar `a = 2`, por lo que el padre leyó `1` en `deref(b)` y sumó `10`. Como el manejador `onfail (m)` corre fuera del `with-handlers` de la hija, un `abort` dentro de ese manejador habría sido atrapado por el padre.

En el caso contrario —cuando la hija termina bien y luego el padre aborta—, `confirmar-transaccion!` detecta que el padre sigue en `pila-transacciones` y transfiere con `agregar-nuevas` al registro del padre las entradas de la hija sobre celdas previas al padre que este aún no había registrado. Así, cuando el padre aborta después, `revertir-transaccion!` deshace tanto las escrituras del padre como las confirmadas por la hija y descarta mediante `primeros-n` las celdas creadas en ambos bloques.

### Cadena de ambientes

```mermaid
graph LR
  EM["rho_m: ambiente-extendido (m = hija)"] -->|extiende| E1["rho_1: ambiente-extendido (a = ref 0, b = ref 1)"]
  E1 -->|extiende| E0["rho_0: ambiente-vacio"]
  classDef empty fill:#eee,stroke:#888,color:#555;
  class E0 empty;
```

---

## 4. Estado del almacén en una transacción

En `src/almacen.rkt`, `almacen-global` guarda las celdas indexadas desde $0$ y `pila-transacciones` apila marcos `una-transaccion(tamano, registro)`.

```text
let saldo = ref(100) in
  begin
    atomic
      let temp = ref(50) in
        begin
          set saldo := -(deref(saldo), deref(temp));
          print(deref(saldo));
          abort("fondos insuficientes")
        end
      end
    onfail (m) -1
    end;
    deref(saldo)
  end
end
```

**Antes de entrar al bloque:**

```mermaid
graph LR
  subgraph almacen_0 ["almacen-global (tamano = 1)"]
    c0["0: entero-val 100"]
  end
  subgraph pila_0 ["pila-transacciones"]
    p0["vacia ()"]
  end
```

**Dentro del bloque, con las escrituras hechas (antes de `abort`):**

```mermaid
graph LR
  subgraph almacen_1 ["almacen-global dentro del bloque (tamano = 2)"]
    d0["0: entero-val 50"]
    d1["1: entero-val 50 (creada adentro)"]
  end
  subgraph diario ["una-transaccion en pila-transacciones"]
    t0["tamano: 1"]
    r0["registro: (0 . entero-val 100)"]
    t0 --> r0
  end
  classDef nuevo fill:#fff3cd,stroke:#b8860b;
  class d0,d1 nuevo;
```

**Después de revertir:**

```mermaid
graph LR
  subgraph almacen_2 ["almacen-global tras revertir (tamano = 1)"]
    e0["0: entero-val 100"]
  end
  subgraph pila_2 ["pila-transacciones"]
    p2["vacia ()"]
  end
```

**Explicación:** al entrar a `atomic`, `abrir-transaccion!` apiló `una-transaccion(1, ())`. Dentro del bloque, `ref(50)` reservó la posición `1`, `set saldo := 50` anotó `(0 . entero-val 100)` en `registro` antes de sobrescribir la posición `0`, y `print(deref(saldo))` imprimió el valor tentativo `50`. Al evaluarse `abort("fondos insuficientes")`, `revertir-transaccion!` desapiló la transacción, restauró la celda `0` a `entero-val 100` con `restaurar-registro!` y recortó `almacen-global` a longitud `1` mediante `primeros-n`, descartando la celda `1`. Por eso `deref(saldo)` devuelve `100` al final. Sin embargo, el `50` impreso en consola permanece visible: las escrituras en `almacen-global` son efectos reversibles controlados por el registro de la transacción, mientras que la salida por `print` es un efecto externo irreversible que no forma parte del almacén.

---

## 5. Referencias

- Friedman, D. P., & Wand, M. *Essentials of Programming Languages*, 3.ª ed., MIT Press, 2008. Secciones 2.1–2.4 (ASTs y `define-datatype`), 3.1–3.4 (`value-of`, ambientes y clausuras), 4.1–4.3 (almacén y referencias explícitas) y 7.1–7.3 (chequeo de tipos).
- Delgado S., C. A. *Proyecto final — Construcción interpretador TxLang-UV*. Enunciado del curso, Universidad del Valle, 2026. Secciones 2, 4.2, 5 y Anexos.
- Implementación del grupo: `src/sintaxis.rkt`, `src/ambiente.rkt`, `src/almacen.rkt`, `src/valores.rkt` y `src/interprete.rkt`.
