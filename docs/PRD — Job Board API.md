 
# PRD: Job Board API
**Versión:** 1.1 - Arquitectura asistida por Claude

---

## Visión del Producto
Una API REST de reclutamiento donde las empresas publican ofertas de trabajo y los candidatos aplican a ellas. Los candidatos viven en un servicio externo; nuestra plataforma los consulta en tiempo real sin almacenarlos.

---

## Actores del Sistema

| Actor | Descripción |
| :--- | :--- |
| **Empresa** | Publica ofertas y gestiona el estado de las postulaciones. |
| **Candidato** | Aplica a ofertas de trabajo. |
| **Servicio de Candidatos** | JSONPlaceholder (fuente externa, solo lectura). |

---

## Entidades del Dominio

### 1. Job (Oferta de trabajo)
*Vive en nuestra base de datos.*

| Campo | Descripción |
| :--- | :--- |
| **ID** | Identificador único |
| **Título** | Título del puesto |
| **Descripción** | Descripción de la oferta |
| **Empresa** | Nombre de la empresa |
| **Ubicación** | Ubicación / modalidad |
| **Fecha** | Fecha de creación |

### 2. Application (Postulación)
*Vive en nuestra base de datos.*

| Campo | Descripción |
| :--- | :--- |
| **ID** | Identificador único |
| **ID externo** | Referencia al ID del candidato externo (JSONPlaceholder) |
| **Referencia** | Referencia a la oferta de trabajo |
| **Fecha de postulación** | Fecha en la que se realizó la postulación |
| **Fecha de actualización** | Fecha del último cambio de estado |

### 3. Candidate (Candidato - Servicio Externo)
*No vive en nuestra base de datos. Se consulta en tiempo real a través de los siguientes endpoints:*

* `GET https://jsonplaceholder.typicode.com/users/{id}`
* `GET https://jsonplaceholder.typicode.com/users`

---

## Features a Construir

| Feature | Descripción |
| :--- | :--- |
| **FEAT-001** | Cliente HTTP del servicio de candidatos |
| **FEAT-002** | CRUD de ofertas de trabajo |
| **FEAT-003** | Aplicar a una oferta |
| **FEAT-004** | Cambiar estado de postulación |
| **FEAT-005** | Búsqueda y filtros de ofertas con paginación |
| **FEAT-006** | Reporte de postulaciones por oferta |
| **FEAT-007** | Manejo centralizado de errores |

---

## Reglas de Negocio

| Regla | Descripción |
| :--- | :--- |
| **RN-001** | Un candidato solo puede postular una vez a la misma oferta. |
| **RN-002** | Solo se puede postular a ofertas con status activo/abierto. |
| **RN-003** | Una postulación en estado final no puede cambiar de estado. |
| **RN-004** | El candidato siempre se valida en JSONPlaceholder antes de crear una postulación. |
| **RN-005** | El status de postulación no puede volver a un estado anterior (ej: de aceptado/rechazado a pendiente). |

---

## Estados de una Postulación

El flujo de transiciones y estados de una postulación se gestiona mediante los siguientes métodos y rutas: