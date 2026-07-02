# CLAUDE.md — [NOMBRE DEL PROYECTO]

## Proyecto
API REST de reclutamiento: las empresas publicam ofertas y los candidatos aplican.
Los candidatos viven en JSONPlaceholder - nunca se almacenan localmente

---

## Documentos del proyecto
Lee solo el documento relevante a la tarea actual, la cual se te indicará en cada prompt.
Cada feature se incluirá en docs/tickets/{feature}, por ejemplo:
docs/tickets/[FEAT-001].md
docs/tickets/[FEAT-002].md
Existen archivos específicos de la arquitectura del proyecto en docs/, los cuales
te indicaré cuándo leer en caso de ser relevantes.

---

## Stack
- **Base de datos:** PostgreSQL
- **Schema:** solo en `scripts` — el ORM nunca modifica DDL
- **Servicio externo:** `https://jsonplaceholder.typicode.com` (solo lectura)
- **Lenguaje/framework:** 
  - PHP 
  - Larave l12
  - VUE 3

---

## Reglas de negocio — siempre vigentes

| Regla | Descripción |
|-------|-------------|
| RN-001 | Un candidato solo puede postular una vez a la misma oferta |
| RN-002 | Solo se puede postular a ofertas con status `open` |
| RN-003 | Una postulación `accepted` o `rejected` no puede cambiar de estado |
| RN-004 | El candidato siempre se valida en JSONPlaceholder antes de crear una postulación |
| RN-005 | El status de postulación no puede volver a `pending` |

Toda regla de negocio vive en la capa de servicio. Nunca en controladores ni repositorios.

---

## Prohibiciones
- No agregar campos que no estén en el archivo docs/PRDJobBoardAPI.md
- No crear endpoints fuera de los definidos en cada FEAT
- No usar `[configuración DDL automática de tu ORM]` — el schema es inmutable desde código
- No ignorar [LA REGLA MÁS CRÍTICA DE TU PROYECTO]