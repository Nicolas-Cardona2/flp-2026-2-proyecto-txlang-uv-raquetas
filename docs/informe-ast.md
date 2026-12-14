# Informe de AST — Proyecto final: TxLang-UV

**Curso:** Fundamentos de Interpretación y Compilación de Lenguajes de Programación — Universidad del Valle, Sede Tuluá.

**Integrantes del grupo:**

| Nombre | Código | Correo institucional |
|---|---:|---|
| Santiago Serrano Morales | 2477006 | serrano.santiago@correounivalle.edu.co |
| Nicolás Cardona García | 2477349 | nicolas.cardona.garcia@correounivalle.edu.co |
| Laura Sofía Echeverry González | 2477067 | echeverry.laura@correounivalle.edu.co |
| Samuel Esteban Peña Jaramillo | 2477399 | samuel.pena@correounivalle.edu.co |

---

## 1. Gramática considerada

La gramática se implementa mediante SLLGEN en `src/sintaxis.rkt`. La especificación léxica y la gramatical se entregan a `sllgen:make-define-datatypes`, que genera los constructores del AST. La raíz de cada programa es `un-programa(registros, expresion)`: contiene cero o más declaraciones de registros y una expresión principal.

### 1.1 Especificación léxica

| Token | Patrón implementado | Acción | Uso |
|---|---|---|---|
| `espacio` | `(whitespace)` | `skip` | Espacios, tabulaciones y saltos de línea. |
| `comentario-linea` | `("//" (arbno (not #\newline)))` | `skip` | Comentario hasta el fin de línea. |
| `comentario-bloque` | `("#\|" (arbno (not #\|)) "\|#")` | `skip` | Comentario delimitado por `#\|` y `\|#`; el patrón no admite `|` en su interior. |
| `identificador` | `(letter (arbno (or letter digit "-" "_" "?")))` | `symbol` | Variables, parámetros, funciones, campos y registros. |
| `numero` | `(digit (arbno digit))` y `("-" digit (arbno digit))` | `number` | Enteros positivos y negativos. |
| `flotante` | `(digit (arbno digit) "." digit (arbno digit))` y variante negativa | `number` | Números de punto flotante. |
| `cadena` | `("\"" (arbno (not #\")) "\"")` | `string` | Cadenas entre comillas dobles. |
| `caracter` | `("'" (not #\') "'")` | `string` | Un carácter entre comillas simples. |

Las palabras reservadas se escriben como literales de la gramática: `record`, `int`, `float`, `bool`, `string`, `char`, `unit`, `ref`, `true`, `false`, `let`, `in`, `end`, `deref`, `set`, `begin`, `if`, `then`, `elif`, `else`, `while`, `do`, `proc`, `apply`, `letrec`, `atomic`, `onfail`, `abort`, `new`, `field`, `and`, `or`, `not`, `concat`, `length`, `to-string`, `to-number` y `print`.

### 1.2 BNF y constructores

La siguiente transcripción sigue las producciones de `src/sintaxis.rkt`. `{...}*` representa cero o más repeticiones y `{...}*(,)` una lista separada por comas.

```bnf
<programa> ::= { <decl-registro> }* <expresion>
               un-programa(registros, exp)

<decl-registro> ::= "record" <identificador> "{"
                    { <identificador> ":" <tipo> }*(,) "}"
                    un-registro(nombre, campos, tipos)

<tipo> ::= "int"                         int-tipo
         | "float"                       float-tipo
         | "bool"                        bool-tipo
         | "string"                      string-tipo
         | "char"                        char-tipo
         | "unit"                        unit-tipo
         | "ref" "(" <tipo> ")"           ref-tipo(subtipo)
         | "(" { <tipo> }*(,) "->" <tipo> ")" proc-tipo(tipos-arg, tipo-ret)
         | <identificador>               registro-tipo(id)

<expresion> ::= <numero>                 lit-exp(numero)
              | <flotante>               flotante-exp(numero)
              | <cadena>                 cadena-exp(cadena)
              | <caracter>               caracter-exp(caracter)
              | "true"                   true-exp
              | "false"                  false-exp
              | "unit"                   unit-exp
              | <identificador>          var-exp(id)
              | "let" { <identificador> "=" <expresion> }*(,)
                "in" <expresion> "end"   let-exp(variables, expresiones, cuerpo)
              | "ref" "(" <expresion> ")" ref-exp(expresion)
              | "deref" "(" <expresion> ")" deref-exp(expresion)
              | "set" <expresion> ":=" <expresion> set-exp(exp-ref, exp-val)
              | "begin" <expresion> { ";" <expresion> }* "end"
                                          begin-exp(primera-exp, otras-exps)
              | "if" <expresion> "then" <expresion>
                { "elif" <expresion> "then" <expresion> }*
                "else" <expresion> "end" if-exp(cond, then, c-elifs, e-elifs, else)
              | "while" <expresion> "do" <expresion> "end"
                                          while-exp(condicion, cuerpo)
              | <primitiva> "(" { <expresion> }*(,) ")"
                                          prim-exp(operador, argumentos)
              | "proc" "(" { <identificador> ":" <tipo> }*(,) ")"
                <expresion> "end"        proc-exp(parametros, tipos, cuerpo)
              | "apply" <expresion> "(" { <expresion> }*(,) ")"
                                          apply-exp(exp-proc, argumentos)
              | "letrec" { <tipo> <identificador>
                "(" { <identificador> ":" <tipo> }*(,) ")" "=" <expresion> }*
                "in" <expresion> "end"   letrec-exp(t-ret, nom, params, t-params, cuerpos, cuerpo)
              | "atomic" <expresion> "onfail" "(" <identificador> ")"
                <expresion> "end"        atomic-exp(cuerpo, identificador, manejador)
              | "abort" "(" <expresion> ")" abort-exp(expresion)
              | "new" <identificador> "{"
                { <identificador> "=" <expresion> }*(,) "}"
                                          new-exp(nombre, campos, expresiones)
              | "field" "(" <expresion> "," <identificador> ")"
                                          field-exp(expresion, nombre-campo)

<primitiva> ::= "+" suma-prim | "-" resta-prim | "*" mult-prim
              | "/" div-prim | "%" mod-prim
              | ">" mayor-prim | "<" menor-prim
              | ">=" mayor-igual-prim | "<=" menor-igual-prim
              | "==" igual-prim | "!=" diferente-prim
              | "and" and-prim | "or" or-prim | "not" not-prim
              | "concat" concat-prim | "length" length-prim
              | "to-string" to-string-prim | "to-number" to-number-prim
              | "print" print-prim
```

### 1.3 Decisiones gramaticales

1. **Acceso a campos:** se usa `field(e, campo)` en lugar de `e.campo`. La forma con punto introduciría recursión por la izquierda en `<expresion>`, que no corresponde al análisis descendente LL(1) usado por SLLGEN.
2. **Construcción de registros:** se usa `new Nombre { ... }`. La palabra `new` permite distinguir la construcción de un registro de una expresión que comienza con un identificador.
3. **Anotaciones de tipo:** los tipos forman parte del AST en declaraciones de registros, procedimientos y `letrec`. El chequeador los utiliza; el evaluador no los trata como valores de ejecución.

---

## 2. Ejemplos de AST

El enunciado, sección 4.2, solicita al menos tres ejemplos por cada punto del proyecto. Para que la cobertura sea verificable, los ejemplos se organizan según los puntos funcionales descritos en las secciones 2.2 a 2.6 del enunciado: estructuras sintácticas, almacén, transacciones, chequeo de tipos y valores. Se presentan tres ejemplos en cada subsección (15 ejemplos en total), además de ejemplos complementarios de las construcciones relevantes. En todos los diagramas se muestra la raíz `un-programa`; los nodos intermedios indican el constructor y sus campos principales.

### 2.1 Estructuras sintácticas (sección 2.2 del enunciado)

#### Ejemplo 1 — Literales y operación aritmética

**Expresión concreta:**

```scheme
+(7.5, 2.5)
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> E["prim-exp"]
  E --> O["suma-prim"]
  E --> A["flotante-exp: 7.5"]
  E --> B["flotante-exp: 2.5"]
```

**Explicación:** el programa contiene una expresión `prim-exp`. Su operador es `suma-prim` y sus argumentos son un entero (`lit-exp`) y un flotante (`flotante-exp`). El árbol conserva la distinción entre ambos constructores literales.

#### Ejemplo 2 — Ligaduras `let` y secuencia `begin`

**Expresión concreta:**

```scheme
let x = 4, y = 6 in
  begin
    print(x);
    +(x, y)
  end
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> L["let-exp"]
  L --> V["variables: x, y"]
  L --> I1["expresión inicial 1: lit-exp 4"]
  L --> I2["expresión inicial 2: lit-exp 6"]
  L --> B["begin-exp"]
  B --> PR["prim-exp: print-prim"]
  PR --> VX["var-exp: x"]
  B --> S["prim-exp: suma-prim"]
  S --> X["var-exp: x"]
  S --> Y["var-exp: y"]
```

**Explicación:** `let-exp` almacena los identificadores y sus expresiones iniciales en listas paralelas, además del cuerpo. El cuerpo es `begin-exp`, que contiene primero una llamada a `print` y después una suma. Las ligaduras del mismo `let` se evalúan en el ambiente exterior, no se ven entre sí.

#### Ejemplo 3 — Condicional `if`, `elif` y `else`

**Expresión concreta:**

```scheme
if >(n, 0) then "positivo"
elif ==(n, 0) then "cero"
else "negativo"
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> I["if-exp"]
  I --> C["condición: prim-exp"]
  C --> G["mayor-prim"]
  C --> N["var-exp: n"]
  C --> Z["lit-exp: 0"]
  I --> T["then: cadena-exp positivo"]
  I --> EC["condición elif: prim-exp"]
  EC --> EQ["igual-prim"]
  EC --> EN["var-exp: n"]
  EC --> EZ["lit-exp: 0"]
  I --> ET["expresión elif: cadena-exp cero"]
  I --> EL["else: cadena-exp negativo"]
```

**Explicación:** `if-exp` contiene la condición principal, su rama `then`, dos listas paralelas para las condiciones y expresiones `elif`, y la rama `else`. Cada comparación se representa mediante `prim-exp` con su constructor de primitiva.

#### Ejemplo 4 — Ciclo `while`

**Expresión concreta:**

```scheme
let c = ref(0) in
  while <(deref(c), 3) do
    set c := +(deref(c), 1)
  end
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> L["let-exp"]
  L --> V["variables: c"]
  L --> R["ref-exp"]
  R --> Z["lit-exp: 0"]
  L --> W["while-exp"]
  W --> C["condición: prim-exp menor-prim"]
  C --> D["deref-exp"]
  D --> VC["var-exp: c"]
  C --> N["lit-exp: 3"]
  W --> S["set-exp"]
  S --> SR["var-exp: c"]
  S --> SUM["prim-exp: suma-prim"]
  SUM --> SD["deref-exp(var-exp c)"]
  SUM --> UNO["lit-exp: 1"]
```

**Explicación:** `while-exp` separa la condición del cuerpo. La condición compara el contenido de la referencia `c` con `3`. El cuerpo modifica la celda con `set-exp`. El ciclo devuelve `unit` al terminar.

#### Ejemplo 5 — Procedimiento y aplicación

**Expresión concreta:**

```scheme
apply proc (x: int) +(x, 1) end (5)
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> A["apply-exp"]
  A --> PR["proc-exp"]
  PR --> PA["parámetro: x"]
  PR --> TI["int-tipo"]
  PR --> CU["prim-exp: suma-prim"]
  CU --> VX["var-exp: x"]
  CU --> U["lit-exp: 1"]
  A --> AR["argumento: lit-exp 5"]
```

**Explicación:** `apply-exp` tiene como operador una expresión `proc-exp` y como argumento un literal entero. El procedimiento declara el parámetro `x` con tipo `int` y su cuerpo suma uno al valor recibido.

#### Ejemplo 6 — Recursión con `letrec`

**Expresión concreta:**

```scheme
letrec
  int suma(n: int) =
    if ==(n, 0) then 0
    else +(n, apply suma (-(n, 1)))
    end
in
  apply suma (3)
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> LR["letrec-exp"]
  LR --> RT["tipo retorno: int-tipo"]
  LR --> FN["nombre: suma"]
  LR --> PA["parámetro: n"]
  LR --> PT["tipo parámetro: int-tipo"]
  LR --> IF["cuerpo: if-exp"]
  IF --> EQ["prim-exp: igual-prim"]
  EQ --> VN["var-exp: n"]
  EQ --> Z["lit-exp: 0"]
  IF --> T["then: lit-exp 0"]
  IF --> ELSE["else: prim-exp suma-prim"]
  ELSE --> N["var-exp: n"]
  ELSE --> AP["apply-exp: suma"]
  AP --> SUB["prim-exp: resta-prim"]
  SUB --> SN["var-exp: n"]
  SUB --> ONE["lit-exp: 1"]
  LR --> BODY["cuerpo letrec: apply-exp"]
  BODY --> NAME["var-exp: suma"]
  BODY --> ARG["lit-exp: 3"]
```

**Explicación:** `letrec-exp` registra el tipo de retorno, el nombre, los parámetros, sus tipos, el cuerpo de la función y la expresión principal. La llamada recursiva aparece como `apply-exp` dentro de la rama `else`.

#### Ejemplo 7 — Declaración y construcción de registro

**Expresión concreta:**

```scheme
record Persona { edad: int, activo: bool }
new Persona { activo = true, edad = 20 }
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> R["un-registro: Persona"]
  R --> F1["campo: edad"]
  F1 --> T1["int-tipo"]
  R --> F2["campo: activo"]
  F2 --> T2["bool-tipo"]
  P --> N["new-exp: Persona"]
  N --> NF1["campo suministrado: activo"]
  NF1 --> B["true-exp"]
  N --> NF2["campo suministrado: edad"]
  NF2 --> I["lit-exp: 20"]
```

**Explicación:** la raíz `un-programa` contiene la declaración `un-registro` y la expresión principal `new-exp`. La declaración conserva los campos y sus tipos. La construcción conserva el orden escrito en el código; la validación comprueba que estén todos los campos requeridos y que sus tipos coincidan.

### 2.2 Almacén y referencias (sección 2.3 del enunciado)

#### Ejemplo 8 — Crear una referencia con `ref`

**Expresión concreta:**

```scheme
let saldo = ref(100) in saldo end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> L["let-exp"]
  L --> V["variable: saldo"]
  L --> R["ref-exp"]
  R --> I["lit-exp: 100"]
  L --> C["cuerpo: var-exp saldo"]
```

**Explicación:** `ref-exp` recibe una expresión inicial. Durante la evaluación se reserva una nueva celda en `almacen-global` y el resultado es una referencia. `let-exp` liga `saldo` a ese valor de referencia.

#### Ejemplo 9 — Leer una referencia con `deref`

**Expresión concreta:**

```scheme
+(deref(saldo), 5)
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> S["prim-exp"]
  S --> O["suma-prim"]
  S --> D["deref-exp"]
  D --> V["var-exp: saldo"]
  S --> I["lit-exp: 5"]
```

**Explicación:** `deref-exp` contiene la expresión que debe producir una referencia. Al evaluarse, consulta el almacén y devuelve el valor guardado en la celda. Ese resultado se utiliza como primer argumento de la suma.

#### Ejemplo 10 — Escribir con `set`

**Expresión concreta:**

```scheme
set saldo := 250
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> S["set-exp"]
  S --> R["referencia: var-exp saldo"]
  S --> V["valor: lit-exp 250"]
```

**Explicación:** `set-exp` tiene dos componentes: la expresión que debe producir la referencia y la expresión del nuevo valor. El chequeador exige que el tipo del valor coincida con el tipo contenido en la referencia. La operación devuelve `unit`.

### 2.3 Transacciones y reversión (sección 2.4 del enunciado)

#### Ejemplo 11 — Transacción que confirma

**Expresión concreta:**

```scheme
atomic
  begin
    set saldo := 80;
    deref(saldo)
  end
onfail (m) -1
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> A["atomic-exp"]
  A --> B["cuerpo: begin-exp"]
  B --> S["set-exp"]
  S --> R["var-exp: saldo"]
  S --> V["lit-exp: 80"]
  B --> D["deref-exp"]
  D --> DV["var-exp: saldo"]
  A --> M["identificador manejador: m"]
  A --> H["manejador: lit-exp -1"]
```

**Explicación:** `atomic-exp` reúne el cuerpo transaccional, el identificador del manejador y la expresión del manejador. Si el cuerpo termina normalmente, se confirma la transacción y el valor del bloque es el valor de la última expresión del `begin`, en este caso el contenido leído de `saldo`.

#### Ejemplo 12 — Aborto y ejecución del manejador

**Expresión concreta:**

```scheme
atomic
  begin
    set saldo := 0;
    abort("saldo inválido")
  end
onfail (mensaje) print(mensaje)
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> A["atomic-exp"]
  A --> B["begin-exp"]
  B --> S["set-exp"]
  S --> R["var-exp: saldo"]
  S --> Z["lit-exp: 0"]
  B --> AB["abort-exp"]
  AB --> MSG["cadena-exp: saldo inválido"]
  A --> ID["identificador: mensaje"]
  A --> H["prim-exp: print-prim"]
  H --> VM["var-exp: mensaje"]
```

**Explicación:** `abort-exp` contiene la expresión que produce el mensaje. Al ocurrir el aborto, la transacción revierte las escrituras realizadas en su almacén y luego evalúa el manejador con el identificador `mensaje` ligado a la cadena del aborto. La salida de `print` es un efecto externo y no se revierte.

#### Ejemplo 13 — Transacciones anidadas

**Expresión concreta:**

```scheme
atomic
  begin
    set saldo := 90;
    atomic abort("hija") onfail (m) unit end;
    deref(saldo)
  end
onfail (e) unit
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> AP["atomic-exp padre"]
  AP --> B["begin-exp"]
  B --> S["set-exp"]
  S --> SR["var-exp: saldo"]
  S --> SV["lit-exp: 90"]
  B --> AH["atomic-exp hija"]
  AH --> AB["abort-exp"]
  AB --> MSG["cadena-exp: hija"]
  AH --> MID["identificador: m"]
  AH --> MH["unit-exp"]
  B --> D["deref-exp"]
  D --> DV["var-exp: saldo"]
  AP --> PID["identificador: e"]
  AP --> PH["unit-exp"]
```

**Explicación:** el árbol de la transacción hija aparece como una subexpresión del `begin-exp` del bloque padre. Si la hija aborta, revierte sus propias escrituras y ejecuta su manejador; el padre continúa. Si un aborto ocurre dentro del manejador de la hija, puede propagarse y ser capturado por el bloque padre.

### 2.4 Chequeo de tipos (sección 2.5 del enunciado)

Los siguientes ejemplos muestran anotaciones y construcciones que el chequeador debe analizar. Los ejemplos ilustran la estructura sintáctica y la información de tipos presente en el AST; no sustituyen las pruebas de aceptación y rechazo del archivo `pruebas-txlang.rkt`.

#### Ejemplo 14 — Tipo de referencia y asignación compatible

**Expresión concreta:**

```scheme
let r = ref(10) in
  set r := 20
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> L["let-exp"]
  L --> V["variable: r"]
  L --> R["ref-exp"]
  R --> I["lit-exp: 10"]
  L --> S["set-exp"]
  S --> RV["var-exp: r"]
  S --> N["lit-exp: 20"]
```

**Explicación:** la expresión inicial `ref(10)` tiene tipo `ref(int)`. Por tanto, el valor asignado a través de `set` debe ser de tipo `int`. El ejemplo presenta una asignación compatible.

#### Ejemplo 15 — Tipo de procedimiento y aplicación

**Expresión concreta:**

```scheme
apply proc (nombre: string, edad: int)
  concat(nombre, to-string(edad))
end ("Ana", 21)
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> A["apply-exp"]
  A --> PR["proc-exp"]
  PR --> P1["parámetro: nombre"]
  P1 --> T1["string-tipo"]
  PR --> P2["parámetro: edad"]
  P2 --> T2["int-tipo"]
  PR --> C["prim-exp: concat-prim"]
  C --> N["var-exp: nombre"]
  C --> TS["prim-exp: to-string-prim"]
  TS --> E["var-exp: edad"]
  A --> ARG1["cadena-exp: Ana"]
  A --> ARG2["lit-exp: 21"]
```

**Explicación:** `proc-exp` almacena los parámetros y sus anotaciones de tipo. El tipo del procedimiento es `(string, int -> string)`. `apply-exp` contiene la expresión del procedimiento y dos argumentos cuyos tipos deben corresponder, en el mismo orden, con los parámetros.

#### Ejemplo 16 — Tipo de registro y acceso a campo

**Expresión concreta:**

```scheme
record Producto { nombre: string, precio: float }
field(new Producto { nombre = "Libro", precio = 12.5 }, precio)
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> R["un-registro: Producto"]
  R --> F1["campo: nombre"]
  F1 --> T1["string-tipo"]
  R --> F2["campo: precio"]
  F2 --> T2["float-tipo"]
  P --> FD["field-exp"]
  FD --> NW["new-exp: Producto"]
  NW --> C1["campo nombre"]
  C1 --> S["cadena-exp: Libro"]
  NW --> C2["campo precio"]
  C2 --> FL["flotante-exp: 12.5"]
  FD --> ID["nombre-campo: precio"]
```

**Explicación:** `registro-tipo` es el constructor utilizado cuando el nombre de un registro aparece como anotación de tipo; en este ejemplo, la declaración `un-registro` establece la estructura de `Producto`. `new-exp` construye el valor con sus campos y `field-exp` accede al campo `precio`. El chequeador comprueba que el registro declare ese campo.

### 2.5 Valores del lenguaje (sección 2.6 del enunciado)

#### Ejemplo 17 — Valores enteros, flotantes y booleanos

**Expresión concreta:**

```scheme
if and(>(4, 2), true) then 3.5 else 0.0 end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> I["if-exp"]
  I --> C["prim-exp: and-prim"]
  C --> G["prim-exp: mayor-prim"]
  G --> A["lit-exp: 4"]
  G --> B["lit-exp: 2"]
  C --> T["true-exp"]
  I --> E1["flotante-exp: 3.5"]
  I --> E2["flotante-exp: 0.0"]
```

**Explicación:** los enteros se representan con `lit-exp`, los flotantes con `flotante-exp` y el booleano verdadero con `true-exp`. La condición del `if` combina una comparación y un valor booleano mediante `and-prim`. Las dos ramas devuelven flotantes.

#### Ejemplo 18 — Cadenas, caracteres y conversiones

**Expresión concreta:**

```scheme
concat("A", to-string(to-number("7")))
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> C["prim-exp: concat-prim"]
  C --> A["cadena-exp: A"]
  C --> TS["prim-exp: to-string-prim"]
  TS --> TN["prim-exp: to-number-prim"]
  TN --> S["cadena-exp: 7"]
```

**Explicación:** `cadena-exp` representa los literales de cadena. Las primitivas `to-number-prim` y `to-string-prim` aparecen como nodos `prim-exp` anidados. La gramática también incluye `caracter-exp`, que se muestra en el ejemplo siguiente.

#### Ejemplo 19 — Valor carácter y valor `unit`

**Expresión concreta:**

```scheme
begin
  print('A');
  unit
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> B["begin-exp"]
  B --> PR["prim-exp: print-prim"]
  PR --> CH["caracter-exp: 'A'"]
  B --> U["unit-exp"]
```

**Explicación:** el literal `'A'` genera `caracter-exp`. La llamada a `print` produce un `prim-exp` y el valor `unit` genera `unit-exp`. `begin-exp` evalúa ambas expresiones en orden y devuelve el resultado de la última, que es `unit`.

#### Ejemplo 20 — Procedimiento como valor y clausura

**Expresión concreta:**

```scheme
let incremento = proc (x: int) +(x, 1) end in
  incremento
end
```

**AST:**

```mermaid
graph TD
  P["un-programa"] --> L["let-exp"]
  L --> V["variable: incremento"]
  L --> PR["proc-exp"]
  PR --> PA["parámetro: x"]
  PA --> TI["int-tipo"]
  PR --> C["prim-exp: suma-prim"]
  C --> X["var-exp: x"]
  C --> U["lit-exp: 1"]
  L --> BODY["cuerpo: var-exp incremento"]
```

**Explicación:** `proc-exp` representa el procedimiento como expresión. Al evaluarse, el intérprete crea una clausura que contiene los parámetros, el cuerpo y el ambiente de definición. `let-exp` liga el identificador `incremento` al valor procedimiento; la expresión final devuelve ese valor.

---

## 3. Traza de evaluación

### 3.1 Programa con transacciones anidadas

**Expresión a evaluar:**

```scheme
let a = ref(1), b = ref(1) in
  begin
    atomic
      begin
        set a := 2;
        atomic
          begin
            set b := 99;
            abort("hija")
          end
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

**Ambientes y notación:**

- \(\rho_0 = \text{empty-env}\).
- \(\ell_0 = \text{referencia-val}(0)\) y \(\ell_1 = \text{referencia-val}(1)\).
- \(\rho_1 = [a \mapsto \ell_0,\ b \mapsto \ell_1]\rho_0\).
- \(\rho_m = [m \mapsto \text{cadena-val}("hija")]\rho_1\).
- \(\sigma\) representa `almacen-global`.
- \(\tau\) representa `pila-transacciones`.
- \(\operatorname{tx}(n,R)\) representa una transacción con tamaño inicial \(n\) y registro \(R\).

**Pasos de evaluación:**

| Paso | Operación | Ambiente | Almacén \(\sigma\) | Pila \(\tau\) | Resultado |
|---:|---|---|---|---|---|
| 1 | Evaluar `ref(1)` para `a` y `b` | \(\rho_0\) | \([0\mapsto1,\ 1\mapsto1]\) | `[]` | \(\ell_0,\ell_1\) |
| 2 | Abrir transacción padre | \(\rho_1\) | \([0\mapsto1,\ 1\mapsto1]\) | \([\operatorname{tx}(2,[])]\) | — |
| 3 | `set a := 2` | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto1]\) | \([\operatorname{tx}(2,[(0,1)])]\) | `unit` |
| 4 | Abrir transacción hija | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto1]\) | \([\operatorname{tx}(2,[]),\operatorname{tx}(2,[(0,1)])]\) | — |
| 5 | `set b := 99` | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto99]\) | \([\operatorname{tx}(2,[(1,1)]),\operatorname{tx}(2,[(0,1)])]\) | `unit` |
| 6 | `abort("hija")` | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto99]\) | Sin cambio | Señal de aborto |
| 7 | Revertir hija | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto1]\) | \([\operatorname{tx}(2,[(0,1)])]\) | — |
| 8 | Ejecutar manejador hija `unit` | \(\rho_m\) | \([0\mapsto2,\ 1\mapsto1]\) | \([\operatorname{tx}(2,[(0,1)])]\) | `unit` |
| 9 | `set b := +(deref(b), 10)` | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto11]\) | \([\operatorname{tx}(2,[(1,1),(0,1)])]\) | `unit` |
| 10 | Confirmar transacción padre | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto11]\) | `[]` | `unit` |
| 11 | Evaluar `+(deref(a), deref(b))` | \(\rho_1\) | \([0\mapsto2,\ 1\mapsto11]\) | `[]` | `entero-val(13)` |

La transacción hija revierte únicamente su escritura sobre `b`, restaurándolo a `1`. El padre conserva su escritura sobre `a`, continúa y escribe `11` en `b`. Al confirmar el padre, ambas escrituras quedan en el almacén. El resultado final es \(2+11=13\).

### 3.2 Cadena de ambientes

```mermaid
graph LR
  EM["rho_m: m = cadena-val hija"] -->|extiende| E1["rho_1: a = ref 0, b = ref 1"]
  E1 -->|extiende| E0["rho_0: empty-env"]
  classDef empty fill:#eee,stroke:#888,color:#555;
  class E0 empty;
```

La cadena muestra el ambiente del manejador de la hija extendiendo el ambiente del programa. \(\rho_1\) extiende directamente `empty-env`; no se agrega un segundo nodo para representar nuevamente el ambiente vacío.

---

## 4. Estado del almacén en una transacción

### 4.1 Programa

```scheme
let saldo = ref(100) in
  begin
    atomic
      let temporal = ref(50) in
        begin
          set saldo := -(deref(saldo), deref(temporal));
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

### 4.2 Antes de entrar al bloque

La referencia `saldo` ocupa la posición `0` y contiene `100`. Todavía no hay transacciones abiertas.

```mermaid
graph LR
  subgraph S0["Almacén antes de atomic (tamaño = 1)"]
    C0["0: entero-val 100"]
  end
  subgraph T0["Pila de transacciones"]
    EMPTY["vacía"]
  end
```

### 4.3 Dentro del bloque, después de las escrituras y antes del aborto

`temporal` crea la celda `1`. La asignación modifica `saldo` a `50`. El registro conserva el valor anterior de la celda `0`.

```mermaid
graph LR
  subgraph S1["Almacén dentro de atomic (tamaño = 2)"]
    D0["0: entero-val 50"]
    D1["1: entero-val 50 (creada dentro)"]
  end
  subgraph T1["Registro de la transacción"]
    SIZE["tamaño inicial: 1"]
    LOG["celda 0 → entero-val 100"]
    SIZE --> LOG
  end
  classDef changed fill:#fff3cd,stroke:#b8860b,color:#333;
  class D0,D1 changed;
```

### 4.4 Después de revertir

La reversión restaura la posición `0` a `100` y trunca el almacén al tamaño inicial `1`; por eso la posición `1` desaparece. La pila queda vacía.

```mermaid
graph LR
  subgraph S2["Almacén después de revertir (tamaño = 1)"]
    E0["0: entero-val 100"]
  end
  subgraph T2["Pila de transacciones"]
    EMPTY2["vacía"]
  end
```

**Explicación:** al abrir `atomic`, la transacción guarda el tamaño inicial del almacén (`1`). La creación de `temporal` añade la posición `1`. Antes de sobrescribir `saldo`, el mecanismo de registro guarda el valor previo de la posición `0`, que era `entero-val 100`. Cuando se ejecuta `abort`, la reversión restaura ese valor y elimina las celdas agregadas después del tamaño inicial. Por eso el almacén vuelve a ser idéntico al de entrada.

La llamada `print` puede haber mostrado `50` antes del aborto. Esa salida es un efecto externo y no forma parte del almacén; por tanto, la reversión de las celdas no borra lo que ya se imprimió. El manejador devuelve `-1`, pero después el programa ejecuta `deref(saldo)`, que lee `100`.

---

## 5. Referencias

- Friedman, D. P., & Wand, M. *Essentials of Programming Languages*, 3.ª ed., MIT Press, 2008. Secciones 2.1–2.4 (representación de programas y AST), 3.1–3.4 (evaluación, ambientes y procedimientos), 4.1–4.3 (almacén y referencias) y 7.1–7.3 (sistemas y chequeo de tipos).
- Delgado S., C. A. *Proyecto final — Construcción de interpretador TxLang-UV*. Enunciado del curso Fundamentos de Interpretación y Compilación de Lenguajes de Programación, Universidad del Valle, 2026. Secciones 2.1–2.6, 4.2 y 5.
- Implementación del grupo: `src/sintaxis.rkt`, `src/ambiente.rkt`, `src/almacen.rkt`, `src/valores.rkt`, `src/tipos.rkt`, `src/interprete.rkt`, `src/unparse.rkt` y `src/interfaz.rkt`.
