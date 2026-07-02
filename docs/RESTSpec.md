# 📦 Modelado de DTOs y Routing — Job Board API

**Arquitecto:** Senior Backend | **Framework:** Laravel 12  
**Base de datos:** PostgreSQL 15 | **Versión:** 1.0

---

## 📋 Tabla de Contenidos

1. [Introducción](#introducción)
2. [Richardson Maturity Model (RMM)](#richardson-maturity-model)
3. [DTOs — JSONPlaceholder (Candidates)](#dtos--jsonplaceholder-candidates)
4. [DTOs — Requests](#dtos--requests)
5. [DTOs — Responses](#dtos--responses)
6. [DTOs — Error Responses](#dtos--error-responses)
7. [Tabla de Routing](#tabla-de-routing)
8. [Ejemplos Completos](#ejemplos-completos)
9. [Convenciones y Buenas Prácticas](#convenciones-y-buenas-prácticas)

---

## Introducción

Este documento especifica **todas las estructuras de datos (DTOs)** que circulan por la Job Board API:

- **Request DTOs**: Datos que envía el cliente
- **Response DTOs**: Datos que retorna el servidor
- **External DTOs**: Estructuras de JSONPlaceholder
- **Error DTOs**: Respuestas de error estandarizadas

Además, se mapean **todos los endpoints** siguiendo el **Richardson Maturity Model (RMM)**, una escala de madurez para APIs REST que evalúa qué tan "RESTful" es un API.

---

## Richardson Maturity Model

El **Richardson Maturity Model** (RMM) tiene 4 niveles de madurez:

```
┌─────────────────────────────────────────────────────────┐
│ Level 0: The Swamp of POX                              │
│ ❌ Una sola URI, una sola acción (GET/POST)             │
│ Ejemplo: POST /api/action?do=create&resource=job       │
└─────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────┐
│ Level 1: Resources                                      │
│ ✅ Múltiples URIs (recursos), una sola acción           │
│ Ejemplo: POST /api/jobs, POST /api/applications         │
│ Todavía usan POST para todo                             │
└─────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────┐
│ Level 2: HTTP Verbs (MÉTODOS)                           │
│ ✅✅ Múltiples URIs, múltiples verbos HTTP              │
│ GET, POST, PUT, PATCH, DELETE                           │
│ Ejemplo: GET /api/jobs, POST /api/jobs,                 │
│          PATCH /api/jobs/{id}, DELETE /api/jobs/{id}    │
│ ⭐ Aquí es donde estamos: JOB BOARD API                 │
└─────────────────────────────────────────────────────────┘
                          ↓
┌─────────────────────────────────────────────────────────┐
│ Level 3: Hypermedia (HATEOAS)                           │
│ ✅✅✅ Level 2 + Links en las respuestas                │
│ Las respuestas incluyen URIs para acciones posibles      │
│ Ejemplo: { id: 1, title: "...", _links: { self, ... }} │
│ 🔮 Futuro: Job Board API v2.0                          │
└─────────────────────────────────────────────────────────┘
```

### 🎯 Nuestro Nivel: **Level 2 — HTTP Verbs**

La Job Board API se implementa en **Level 2** (HTTP Verbs), que es el estándar de facto para la mayoría de APIs REST modernas:

✅ Múltiples recursos (jobs, applications, candidates)  
✅ Múltiples verbos HTTP (GET, POST, PATCH, DELETE)  
✅ Códigos de estado HTTP apropiados (200, 201, 204, 400, 404, 422)  
✅ URIs intuitivas y predecibles  
⏭️ (Future) HATEOAS para Level 3  

---

## DTOs — JSONPlaceholder (Candidates)

Estos DTOs representan los datos que retorna **JSONPlaceholder** cuando consultamos candidatos.

### DTO: CandidateFromJsonPlaceholder

Datos que retorna `GET https://jsonplaceholder.typicode.com/users/{id}`

```typescript
// app/DTOs/External/CandidateFromJsonPlaceholder.php
namespace App\DTOs\External;

/**
 * DTO para candidatos del servicio externo JSONPlaceholder
 * NO se almacenan en la BD — se consultan en tiempo real
 * Válido para RN-004: validar candidato existe
 */
class CandidateFromJsonPlaceholder
{
    public function __construct(
        public int $id,              // Identificador único
        public string $name,         // Nombre completo
        public string $username,     // Username (opcional, UI)
        public string $email,        // Email de contacto
        public ?string $phone = null,    // Teléfono (opcional)
        public ?string $website = null,  // Website (no usado)
        public ?array $address = null,   // Dirección (no usado)
        public ?array $company = null    // Empresa (no confundir con job.company)
    ) {}

    /**
     * Factory: desde respuesta JSON de JSONPlaceholder
     */
    public static function fromArray(array $data): self
    {
        return new self(
            id: $data['id'],
            name: $data['name'],
            username: $data['username'],
            email: $data['email'],
            phone: $data['phone'] ?? null,
            website: $data['website'] ?? null,
            address: $data['address'] ?? null,
            company: $data['company'] ?? null
        );
    }

    /**
     * Convertir a array (para respuestas JSON)
     */
    public function toArray(): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'username' => $this->username,
            'email' => $this->email,
            'phone' => $this->phone,
            // Omitir website, address, company (no necesarios)
        ];
    }
}
```

**Campos que se usan:**
- ✅ `id` — Identificación del candidato
- ✅ `name` — Nombre para mostrar en reportes
- ✅ `email` — Contacto del candidato
- ⚠️ `phone` — Opcional, información adicional
- ❌ `website`, `address`, `company` — Se ignoran

---

## DTOs — Requests

Estos DTOs representan los datos que **envía el cliente** a nuestros endpoints.

### 1️⃣ Jobs — Request DTOs

#### DTO: StoreJobRequest

Para `POST /api/jobs` — Crear nueva oferta

```php
// app/DTOs/Requests/StoreJobRequest.php
namespace App\DTOs\Requests;

/**
 * DTO para crear una oferta de trabajo
 * Corresponde a FEAT-002: CRUD de ofertas
 */
class StoreJobRequest
{
    public function __construct(
        public string $title,           // Título del puesto (max 255)
        public string $description,     // Descripción detallada (no vacía)
        public string $company,         // Nombre empresa (max 255)
        public string $location,        // Ubicación o modalidad (max 255)
        public ?string $status = 'open' // Status: open|closed (default: open)
    ) {}

    /**
     * Validación de reglas Laravel
     */
    public static function rules(): array
    {
        return [
            'title' => 'required|string|max:255|min:3',
            'description' => 'required|string|min:10',
            'company' => 'required|string|max:255|min:2',
            'location' => 'required|string|max:255|min:2',
            'status' => 'nullable|in:open,closed',
        ];
    }

    /**
     * Mensajes de validación personalizados
     */
    public static function messages(): array
    {
        return [
            'title.required' => 'Job title is required',
            'title.min' => 'Job title must be at least 3 characters',
            'description.min' => 'Description must be at least 10 characters',
            'status.in' => 'Status must be either "open" or "closed"',
        ];
    }

    /**
     * Factory: desde request HTTP
     */
    public static function fromRequest(\Illuminate\Http\Request $request): self
    {
        return new self(
            title: $request->input('title'),
            description: $request->input('description'),
            company: $request->input('company'),
            location: $request->input('location'),
            status: $request->input('status', 'open')
        );
    }
}
```

#### DTO: UpdateJobRequest

Para `PATCH /api/jobs/{id}` — Actualizar oferta

```php
// app/DTOs/Requests/UpdateJobRequest.php
namespace App\DTOs\Requests;

/**
 * DTO para actualizar una oferta
 * Todos los campos son opcionales
 */
class UpdateJobRequest
{
    public function __construct(
        public ?string $title = null,
        public ?string $description = null,
        public ?string $company = null,
        public ?string $location = null,
        public ?string $status = null
    ) {}

    public static function rules(): array
    {
        return [
            'title' => 'nullable|string|max:255|min:3',
            'description' => 'nullable|string|min:10',
            'company' => 'nullable|string|max:255|min:2',
            'location' => 'nullable|string|max:255|min:2',
            'status' => 'nullable|in:open,closed',
        ];
    }

    public static function fromRequest(\Illuminate\Http\Request $request): self
    {
        return new self(
            title: $request->input('title'),
            description: $request->input('description'),
            company: $request->input('company'),
            location: $request->input('location'),
            status: $request->input('status')
        );
    }

    /**
     * Convertir a array, omitiendo nulos
     * Para pasar a Repository->update()
     */
    public function toArray(): array
    {
        return array_filter([
            'title' => $this->title,
            'description' => $this->description,
            'company' => $this->company,
            'location' => $this->location,
            'status' => $this->status,
        ], fn($v) => $v !== null);
    }
}
```

---

### 2️⃣ Applications — Request DTOs

#### DTO: StoreApplicationRequest

Para `POST /api/applications` — Postular a una oferta

```php
// app/DTOs/Requests/StoreApplicationRequest.php
namespace App\DTOs\Requests;

/**
 * DTO para crear una postulación
 * Corresponde a FEAT-003: Aplicar a oferta
 * Valida RN-001, RN-002, RN-004
 */
class StoreApplicationRequest
{
    public function __construct(
        public int $candidate_id,  // ID del candidato (JSONPlaceholder)
        public int $job_id         // ID de la oferta
    ) {}

    public static function rules(): array
    {
        return [
            'candidate_id' => 'required|integer|min:1',
            'job_id' => 'required|integer|exists:jobs,id',
        ];
    }

    public static function messages(): array
    {
        return [
            'candidate_id.required' => 'Candidate ID is required',
            'job_id.required' => 'Job ID is required',
            'job_id.exists' => 'Job not found',
        ];
    }

    public static function fromRequest(\Illuminate\Http\Request $request): self
    {
        return new self(
            candidate_id: $request->input('candidate_id'),
            job_id: $request->input('job_id')
        );
    }
}
```

#### DTO: UpdateApplicationStatusRequest

Para `PATCH /api/applications/{id}/status` — Cambiar estado

```php
// app/DTOs/Requests/UpdateApplicationStatusRequest.php
namespace App\DTOs\Requests;

/**
 * DTO para cambiar estado de postulación
 * Corresponde a FEAT-004
 * Valida RN-003, RN-005
 */
class UpdateApplicationStatusRequest
{
    public function __construct(
        public string $status  // pending | accepted | rejected
    ) {}

    public static function rules(): array
    {
        return [
            'status' => 'required|in:pending,accepted,rejected',
        ];
    }

    public static function messages(): array
    {
        return [
            'status.required' => 'Status is required',
            'status.in' => 'Status must be pending, accepted, or rejected',
        ];
    }

    public static function fromRequest(\Illuminate\Http\Request $request): self
    {
        return new self(
            status: $request->input('status')
        );
    }
}
```

---

## DTOs — Responses

Estos DTOs representan los datos que **retorna nuestro servidor**.

### 1️⃣ Jobs — Response DTOs

#### DTO: JobResponse

Respuesta estándar para una oferta

```php
// app/DTOs/Responses/JobResponse.php
namespace App\DTOs\Responses;

use Carbon\Carbon;

/**
 * DTO para responder con datos de una oferta
 */
class JobResponse
{
    public function __construct(
        public int $id,
        public string $title,
        public string $description,
        public string $company,
        public string $location,
        public string $status,              // open | closed
        public Carbon $created_at,
        public Carbon $updated_at
    ) {}

    /**
     * Factory: desde modelo Eloquent Job
     */
    public static function fromModel(\App\Models\Job $job): self
    {
        return new self(
            id: $job->id,
            title: $job->title,
            description: $job->description,
            company: $job->company,
            location: $job->location,
            status: $job->status,
            created_at: $job->created_at,
            updated_at: $job->updated_at
        );
    }

    /**
     * Convertir a JSON para respuesta HTTP
     */
    public function toArray(): array
    {
        return [
            'id' => $this->id,
            'title' => $this->title,
            'description' => $this->description,
            'company' => $this->company,
            'location' => $this->location,
            'status' => $this->status,
            'created_at' => $this->created_at->toIso8601String(),
            'updated_at' => $this->updated_at->toIso8601String(),
        ];
    }
}
```

#### DTO: JobListResponse

Respuesta para listar ofertas con paginación (FEAT-005)

```php
// app/DTOs/Responses/JobListResponse.php
namespace App\DTOs\Responses;

/**
 * DTO para responder listado paginado de ofertas
 * Incluye metadatos de paginación
 */
class JobListResponse
{
    public function __construct(
        public array $jobs,        // Array de JobResponse
        public int $total,
        public int $per_page,
        public int $current_page,
        public int $last_page
    ) {}

    /**
     * Factory: desde Paginator de Laravel
     */
    public static function fromPaginator($paginator): self
    {
        $jobs = collect($paginator->items())
            ->map(fn($job) => JobResponse::fromModel($job))
            ->toArray();

        return new self(
            jobs: $jobs,
            total: $paginator->total(),
            per_page: $paginator->perPage(),
            current_page: $paginator->currentPage(),
            last_page: $paginator->lastPage()
        );
    }

    public function toArray(): array
    {
        return [
            'data' => array_map(fn($job) => $job->toArray(), $this->jobs),
            'pagination' => [
                'total' => $this->total,
                'per_page' => $this->per_page,
                'current_page' => $this->current_page,
                'last_page' => $this->last_page,
            ],
        ];
    }
}
```

---

### 2️⃣ Applications — Response DTOs

#### DTO: ApplicationResponse

Respuesta estándar para una postulación

```php
// app/DTOs/Responses/ApplicationResponse.php
namespace App\DTOs\Responses;

use Carbon\Carbon;

/**
 * DTO para responder con datos de una postulación
 * Incluye información del candidato desde JSONPlaceholder
 */
class ApplicationResponse
{
    public function __construct(
        public int $id,
        public int $candidate_id,
        public int $job_id,
        public string $status,                      // pending | accepted | rejected
        public ?array $candidate,                   // Datos de JSONPlaceholder
        public ?array $job,                         // Datos resumidos de la oferta
        public Carbon $applied_at,
        public Carbon $updated_at
    ) {}

    /**
     * Factory: desde modelo Eloquent Application
     * Opcionalmente, carga datos del candidato desde JSONPlaceholder
     */
    public static function fromModel(
        \App\Models\Application $application,
        bool $includeCandidateData = true,
        bool $includeJobData = true
    ): self {
        $candidateData = null;
        $jobData = null;

        if ($includeCandidateData) {
            // Consultar JSONPlaceholder (o caché)
            $candidateService = app(\App\Services\CandidateService::class);
            try {
                $candidate = $candidateService->getCandidateById($application->candidate_id);
                $candidateData = $candidate;
            } catch (\Exception $e) {
                $candidateData = null; // Si falla, omitir
            }
        }

        if ($includeJobData) {
            $jobData = [
                'id' => $application->job->id,
                'title' => $application->job->title,
                'company' => $application->job->company,
            ];
        }

        return new self(
            id: $application->id,
            candidate_id: $application->candidate_id,
            job_id: $application->job_id,
            status: $application->status,
            candidate: $candidateData,
            job: $jobData,
            applied_at: $application->applied_at,
            updated_at: $application->updated_at
        );
    }

    public function toArray(): array
    {
        return [
            'id' => $this->id,
            'candidate_id' => $this->candidate_id,
            'candidate' => $this->candidate,
            'job_id' => $this->job_id,
            'job' => $this->job,
            'status' => $this->status,
            'applied_at' => $this->applied_at->toIso8601String(),
            'updated_at' => $this->updated_at->toIso8601String(),
        ];
    }
}
```

#### DTO: ApplicationReportResponse

Respuesta para el reporte de postulaciones por oferta (FEAT-006)

```php
// app/DTOs/Responses/ApplicationReportResponse.php
namespace App\DTOs\Responses;

/**
 * DTO para el reporte de postulaciones de una oferta
 * GET /api/applications/{job_id}
 * Incluye resumen de estados
 */
class ApplicationReportResponse
{
    public function __construct(
        public int $job_id,
        public string $job_title,
        public string $company,
        public int $total_applications,
        public int $pending_count,
        public int $accepted_count,
        public int $rejected_count,
        public array $applications  // Array de ApplicationResponse
    ) {}

    /**
     * Factory: desde datos agregados
     */
    public static function fromJobData(
        int $jobId,
        string $jobTitle,
        string $company,
        array $applications // Modelos Eloquent
    ): self {
        $applicationResponses = array_map(
            fn($app) => ApplicationResponse::fromModel($app, includeCandidateData: true),
            $applications
        );

        $total = count($applications);
        $pending = count(array_filter($applications, fn($a) => $a->status === 'pending'));
        $accepted = count(array_filter($applications, fn($a) => $a->status === 'accepted'));
        $rejected = count(array_filter($applications, fn($a) => $a->status === 'rejected'));

        return new self(
            job_id: $jobId,
            job_title: $jobTitle,
            company: $company,
            total_applications: $total,
            pending_count: $pending,
            accepted_count: $accepted,
            rejected_count: $rejected,
            applications: $applicationResponses
        );
    }

    public function toArray(): array
    {
        return [
            'job' => [
                'id' => $this->job_id,
                'title' => $this->job_title,
                'company' => $this->company,
            ],
            'summary' => [
                'total_applications' => $this->total_applications,
                'pending' => $this->pending_count,
                'accepted' => $this->accepted_count,
                'rejected' => $this->rejected_count,
            ],
            'applications' => array_map(
                fn($app) => $app->toArray(),
                $this->applications
            ),
        ];
    }
}
```

---

### 3️⃣ Candidates — Response DTOs

#### DTO: CandidateResponse

Respuesta para un candidato desde JSONPlaceholder

```php
// app/DTOs/Responses/CandidateResponse.php
namespace App\DTOs\Responses;

/**
 * DTO para responder con datos de un candidato
 * Datos vienen de JSONPlaceholder, se retornan con algunos campos omitidos
 */
class CandidateResponse
{
    public function __construct(
        public int $id,
        public string $name,
        public string $username,
        public string $email,
        public ?string $phone = null
    ) {}

    /**
     * Factory: desde DTO externo
     */
    public static function fromExternal(\App\DTOs\External\CandidateFromJsonPlaceholder $candidate): self
    {
        return new self(
            id: $candidate->id,
            name: $candidate->name,
            username: $candidate->username,
            email: $candidate->email,
            phone: $candidate->phone
        );
    }

    public function toArray(): array
    {
        return [
            'id' => $this->id,
            'name' => $this->name,
            'username' => $this->username,
            'email' => $this->email,
            'phone' => $this->phone,
        ];
    }
}
```

#### DTO: CandidateListResponse

Respuesta para listar candidatos

```php
// app/DTOs/Responses/CandidateListResponse.php
namespace App\DTOs\Responses;

/**
 * DTO para responder listado de candidatos
 */
class CandidateListResponse
{
    public function __construct(
        public array $candidates  // Array de CandidateResponse
    ) {}

    /**
     * Factory: desde array de DTOs externos
     */
    public static function fromExternal(array $externalCandidates): self
    {
        $candidates = array_map(
            fn($ext) => CandidateResponse::fromExternal($ext),
            $externalCandidates
        );

        return new self(candidates: $candidates);
    }

    public function toArray(): array
    {
        return [
            'data' => array_map(fn($c) => $c->toArray(), $this->candidates),
            'total' => count($this->candidates),
        ];
    }
}
```

---

## DTOs — Error Responses

Respuestas estandarizadas para errores.

### DTO: ErrorResponse

Respuesta genérica de error

```php
// app/DTOs/Responses/ErrorResponse.php
namespace App\DTOs\Responses;

use Carbon\Carbon;

/**
 * DTO para responder con errores
 * Se usa en toda la aplicación para consistencia
 */
class ErrorResponse
{
    public function __construct(
        public string $error,              // Tipo de error (e.g., "validation_error")
        public string $message,            // Mensaje descriptivo
        public int $status,                // Código HTTP (400, 404, 422, etc.)
        public ?array $details = null,     // Detalles adicionales
        public string $timestamp = '',
        public ?string $path = null
    ) {
        $this->timestamp = $this->timestamp ?: Carbon::now()->toIso8601String();
    }

    public function toArray(): array
    {
        $response = [
            'error' => $this->error,
            'message' => $this->message,
            'status' => $this->status,
            'timestamp' => $this->timestamp,
        ];

        if ($this->details) {
            $response['details'] = $this->details;
        }

        if ($this->path) {
            $response['path'] = $this->path;
        }

        return $response;
    }
}
```

### Error Catalog

Errores específicos de la aplicación:

#### 400 — Bad Request

```php
new ErrorResponse(
    error: 'bad_request',
    message: 'The request body is malformed',
    status: 400
)
```

#### 404 — Not Found

```php
// Job no encontrado
new ErrorResponse(
    error: 'job_not_found',
    message: 'Job with ID 999 does not exist',
    status: 404,
    details: ['job_id' => 999]
)

// Application no encontrada
new ErrorResponse(
    error: 'application_not_found',
    message: 'Application with ID 999 does not exist',
    status: 404,
    details: ['application_id' => 999]
)

// Candidate no encontrado en JSONPlaceholder
new ErrorResponse(
    error: 'candidate_not_found',
    message: 'Candidate with ID 999 does not exist in JSONPlaceholder',
    status: 404,
    details: ['candidate_id' => 999]
)
```

#### 422 — Unprocessable Entity (Validación)

```php
// Error de validación en request
new ErrorResponse(
    error: 'validation_error',
    message: 'The given data was invalid',
    status: 422,
    details: [
        'title' => ['Title is required'],
        'description' => ['Description must be at least 10 characters'],
    ]
)
```

#### 422 — Violación de Regla de Negocio

```php
// RN-001: Candidato ya postulo a esta oferta
new ErrorResponse(
    error: 'duplicate_application',
    message: 'Candidate already applied to this job (RN-001)',
    status: 422,
    details: [
        'candidate_id' => 5,
        'job_id' => 3,
        'rule' => 'RN-001'
    ]
)

// RN-002: No se puede postular a oferta cerrada
new ErrorResponse(
    error: 'job_closed',
    message: 'Cannot apply to a closed job (RN-002)',
    status: 422,
    details: [
        'job_id' => 5,
        'status' => 'closed',
        'rule' => 'RN-002'
    ]
)

// RN-003: No se puede cambiar estado final
new ErrorResponse(
    error: 'application_finalized',
    message: 'Cannot change status of a finalized application (RN-003)',
    status: 422,
    details: [
        'application_id' => 10,
        'current_status' => 'accepted',
        'rule' => 'RN-003'
    ]
)

// RN-005: No se puede volver a pending
new ErrorResponse(
    error: 'invalid_status_transition',
    message: 'Cannot revert to pending status (RN-005)',
    status: 422,
    details: [
        'application_id' => 10,
        'current_status' => 'accepted',
        'new_status' => 'pending',
        'rule' => 'RN-005'
    ]
)
```

#### 500 — Internal Server Error

```php
new ErrorResponse(
    error: 'internal_server_error',
    message: 'An unexpected error occurred',
    status: 500,
    details: ['trace_id' => 'uuid...'] // Para logging
)
```

---

## Tabla de Routing

Todos los endpoints mapeados con **Richardson Maturity Model Level 2**.

### 📊 Resumen de Endpoints

| Método | Endpoint | Feature | DTO Request | DTO Response | RMM Level |
|--------|----------|---------|-------------|--------------|-----------|
| **POST** | `/api/jobs` | FEAT-002 | StoreJobRequest | JobResponse | Level 2 |
| **GET** | `/api/jobs` | FEAT-005 | — | JobListResponse | Level 2 |
| **GET** | `/api/jobs/{id}` | FEAT-002 | — | JobResponse | Level 2 |
| **PATCH** | `/api/jobs/{id}` | FEAT-002 | UpdateJobRequest | JobResponse | Level 2 |
| **DELETE** | `/api/jobs/{id}` | FEAT-002 | — | 204 No Content | Level 2 |
| **POST** | `/api/applications` | FEAT-003 | StoreApplicationRequest | ApplicationResponse | Level 2 |
| **GET** | `/api/applications/{job_id}` | FEAT-006 | — | ApplicationReportResponse | Level 2 |
| **PATCH** | `/api/applications/{id}/status` | FEAT-004 | UpdateApplicationStatusRequest | ApplicationResponse | Level 2 |
| **GET** | `/api/candidates` | FEAT-001 | — | CandidateListResponse | Level 2 |
| **GET** | `/api/candidates/{id}` | FEAT-001 | — | CandidateResponse | Level 2 |

---

### 📝 Detalles de Cada Endpoint

#### **JOBS**

##### 1. Crear Oferta
```
POST /api/jobs
Content-Type: application/json
Authorization: Bearer {token}

Código HTTP: 201 Created
Feature: FEAT-002
RMM: Level 2
```

##### 2. Listar Ofertas (con paginación y filtros)
```
GET /api/jobs?status=open&company=TechCorp&location=Remote&page=1&per_page=10
Authorization: Bearer {token}

Código HTTP: 200 OK
Feature: FEAT-005
RMM: Level 2
```

**Query Parameters:**
- `status` (optional): `open` | `closed`
- `company` (optional): Nombre de empresa (búsqueda parcial)
- `location` (optional): Ubicación (búsqueda parcial)
- `page` (optional, default: 1): Página de resultados
- `per_page` (optional, default: 10): Resultados por página

##### 3. Obtener Oferta
```
GET /api/jobs/{id}
Authorization: Bearer {token}

Código HTTP: 200 OK | 404 Not Found
Feature: FEAT-002
RMM: Level 2
```

##### 4. Actualizar Oferta
```
PATCH /api/jobs/{id}
Content-Type: application/json
Authorization: Bearer {token}

Código HTTP: 200 OK | 404 Not Found
Feature: FEAT-002
RMM: Level 2
```

**Nota:** Todos los campos son opcionales. Solo se actualizan los que se envíen.

##### 5. Eliminar Oferta
```
DELETE /api/jobs/{id}
Authorization: Bearer {token}

Código HTTP: 204 No Content | 404 Not Found
Feature: FEAT-002
RMM: Level 2

Nota: Al eliminar una oferta, todas sus postulaciones se eliminan
      en cascada (ON DELETE CASCADE).
```

---

#### **APPLICATIONS**

##### 1. Crear Postulación (Aplicar a oferta)
```
POST /api/applications
Content-Type: application/json
Authorization: Bearer {token}

Código HTTP: 201 Created | 422 Unprocessable Entity
Feature: FEAT-003
RMM: Level 2

Valida:
- RN-001: Candidato no postule 2 veces
- RN-002: Oferta está abierta
- RN-004: Candidato existe en JSONPlaceholder
```

##### 2. Listar Postulaciones de una Oferta (Reporte)
```
GET /api/applications/{job_id}
Authorization: Bearer {token}

Código HTTP: 200 OK | 404 Not Found
Feature: FEAT-006
RMM: Level 2

Retorna:
- Resumen (total, pending, accepted, rejected)
- Lista de postulaciones con datos de candidatos
```

##### 3. Cambiar Estado de Postulación
```
PATCH /api/applications/{id}/status
Content-Type: application/json
Authorization: Bearer {token}

Body: { "status": "accepted" | "rejected" | "pending" }

Código HTTP: 200 OK | 404 Not Found | 422 Unprocessable Entity
Feature: FEAT-004
RMM: Level 2

Valida:
- RN-003: No cambiar si status final (accepted/rejected)
- RN-005: No volver a pending
- Auditoría automática en application_status_history
```

---

#### **CANDIDATES**

##### 1. Listar Candidatos
```
GET /api/candidates
Authorization: Bearer {token}

Código HTTP: 200 OK
Feature: FEAT-001
RMM: Level 2

Nota: Datos en tiempo real desde JSONPlaceholder (caché 1 hora)
```

##### 2. Obtener Candidato
```
GET /api/candidates/{id}
Authorization: Bearer {token}

Código HTTP: 200 OK | 404 Not Found
Feature: FEAT-001
RMM: Level 2

Nota: Valida que candidato existe antes de retornar
```

---

## Ejemplos Completos

### Ejemplo 1: Crear una Oferta

**Request:**
```bash
curl -X POST http://localhost:8000/api/jobs \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "title": "Senior Backend Developer",
    "description": "Buscamos un backend developer con 5+ años en Python/Django...",
    "company": "TechCorp",
    "location": "Remote",
    "status": "open"
  }'
```

**Response (201 Created):**
```json
{
  "id": 1,
  "title": "Senior Backend Developer",
  "description": "Buscamos un backend developer con 5+ años en Python/Django...",
  "company": "TechCorp",
  "location": "Remote",
  "status": "open",
  "created_at": "2024-01-15T10:30:00Z",
  "updated_at": "2024-01-15T10:30:00Z"
}
```

---

### Ejemplo 2: Listar Ofertas con Filtros

**Request:**
```bash
curl -X GET "http://localhost:8000/api/jobs?status=open&company=TechCorp&page=1&per_page=5" \
  -H "Authorization: Bearer eyJ0eXAi..."
```

**Response (200 OK):**
```json
{
  "data": [
    {
      "id": 1,
      "title": "Senior Backend Developer",
      "description": "Buscamos un backend developer...",
      "company": "TechCorp",
      "location": "Remote",
      "status": "open",
      "created_at": "2024-01-15T10:30:00Z",
      "updated_at": "2024-01-15T10:30:00Z"
    },
    {
      "id": 3,
      "title": "DevOps Engineer",
      "description": "Kubernetes, AWS, CI/CD pipelines...",
      "company": "TechCorp",
      "location": "Hybrid (Santiago)",
      "status": "open",
      "created_at": "2024-01-14T14:20:00Z",
      "updated_at": "2024-01-14T14:20:00Z"
    }
  ],
  "pagination": {
    "total": 2,
    "per_page": 5,
    "current_page": 1,
    "last_page": 1
  }
}
```

---

### Ejemplo 3: Postular a una Oferta (con validaciones)

#### Caso A: Éxito

**Request:**
```bash
curl -X POST http://localhost:8000/api/applications \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "candidate_id": 1,
    "job_id": 1
  }'
```

**Response (201 Created):**
```json
{
  "id": 5,
  "candidate_id": 1,
  "candidate": {
    "id": 1,
    "name": "Leanne Graham",
    "username": "Bret",
    "email": "Sincere@april.biz",
    "phone": "1-770-736-8031"
  },
  "job_id": 1,
  "job": {
    "id": 1,
    "title": "Senior Backend Developer",
    "company": "TechCorp"
  },
  "status": "pending",
  "applied_at": "2024-01-15T11:45:00Z",
  "updated_at": "2024-01-15T11:45:00Z"
}
```

#### Caso B: Error RN-001 (Candidato ya postulo)

**Response (422 Unprocessable Entity):**
```json
{
  "error": "duplicate_application",
  "message": "Candidate already applied to this job (RN-001)",
  "status": 422,
  "details": {
    "candidate_id": 1,
    "job_id": 1,
    "rule": "RN-001"
  },
  "timestamp": "2024-01-15T11:46:00Z",
  "path": "/api/applications"
}
```

#### Caso C: Error RN-002 (Oferta cerrada)

**Response (422 Unprocessable Entity):**
```json
{
  "error": "job_closed",
  "message": "Cannot apply to a closed job (RN-002)",
  "status": 422,
  "details": {
    "job_id": 5,
    "status": "closed",
    "rule": "RN-002"
  },
  "timestamp": "2024-01-15T11:47:00Z",
  "path": "/api/applications"
}
```

#### Caso D: Error RN-004 (Candidato no existe)

**Response (404 Not Found):**
```json
{
  "error": "candidate_not_found",
  "message": "Candidate with ID 9999 does not exist in JSONPlaceholder",
  "status": 404,
  "details": {
    "candidate_id": 9999
  },
  "timestamp": "2024-01-15T11:48:00Z",
  "path": "/api/applications"
}
```

---

### Ejemplo 4: Cambiar Estado de Postulación

#### Caso A: Éxito (pending → accepted)

**Request:**
```bash
curl -X PATCH http://localhost:8000/api/applications/5/status \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "status": "accepted"
  }'
```

**Response (200 OK):**
```json
{
  "id": 5,
  "candidate_id": 1,
  "candidate": {
    "id": 1,
    "name": "Leanne Graham",
    "username": "Bret",
    "email": "Sincere@april.biz",
    "phone": "1-770-736-8031"
  },
  "job_id": 1,
  "job": {
    "id": 1,
    "title": "Senior Backend Developer",
    "company": "TechCorp"
  },
  "status": "accepted",
  "applied_at": "2024-01-15T11:45:00Z",
  "updated_at": "2024-01-15T12:00:00Z"
}
```

#### Caso B: Error RN-003 (No cambiar estado final)

**Request:**
```bash
curl -X PATCH http://localhost:8000/api/applications/5/status \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "status": "rejected"
  }'
```

**Response (422 Unprocessable Entity):**
```json
{
  "error": "application_finalized",
  "message": "Cannot change status of a finalized application (RN-003)",
  "status": 422,
  "details": {
    "application_id": 5,
    "current_status": "accepted",
    "rule": "RN-003"
  },
  "timestamp": "2024-01-15T12:01:00Z",
  "path": "/api/applications/5/status"
}
```

#### Caso C: Error RN-005 (No volver a pending)

**Request:**
```bash
curl -X PATCH http://localhost:8000/api/applications/5/status \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "status": "pending"
  }'
```

**Response (422 Unprocessable Entity):**
```json
{
  "error": "invalid_status_transition",
  "message": "Cannot revert to pending status (RN-005)",
  "status": 422,
  "details": {
    "application_id": 5,
    "current_status": "accepted",
    "new_status": "pending",
    "rule": "RN-005"
  },
  "timestamp": "2024-01-15T12:02:00Z",
  "path": "/api/applications/5/status"
}
```

---

### Ejemplo 5: Obtener Reporte de Postulaciones

**Request:**
```bash
curl -X GET http://localhost:8000/api/applications/1 \
  -H "Authorization: Bearer eyJ0eXAi..."
```

**Response (200 OK):**
```json
{
  "job": {
    "id": 1,
    "title": "Senior Backend Developer",
    "company": "TechCorp"
  },
  "summary": {
    "total_applications": 4,
    "pending": 2,
    "accepted": 1,
    "rejected": 1
  },
  "applications": [
    {
      "id": 5,
      "candidate_id": 1,
      "candidate": {
        "id": 1,
        "name": "Leanne Graham",
        "username": "Bret",
        "email": "Sincere@april.biz",
        "phone": "1-770-736-8031"
      },
      "status": "accepted",
      "applied_at": "2024-01-15T11:45:00Z",
      "updated_at": "2024-01-15T12:00:00Z"
    },
    {
      "id": 6,
      "candidate_id": 2,
      "candidate": {
        "id": 2,
        "name": "Ervin Howell",
        "username": "Antonette",
        "email": "Shanna@melissa.tv",
        "phone": "010-692-6593"
      },
      "status": "pending",
      "applied_at": "2024-01-14T15:30:00Z",
      "updated_at": "2024-01-14T15:30:00Z"
    }
  ]
}
```

---

### Ejemplo 6: Error de Validación

**Request (campos faltantes):**
```bash
curl -X POST http://localhost:8000/api/jobs \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer eyJ0eXAi..." \
  -d '{
    "title": "Dev",
    "description": "Short"
  }'
```

**Response (422 Unprocessable Entity):**
```json
{
  "error": "validation_error",
  "message": "The given data was invalid",
  "status": 422,
  "details": {
    "title": [
      "Job title must be at least 3 characters"
    ],
    "description": [
      "Description must be at least 10 characters"
    ],
    "company": [
      "Company is required"
    ],
    "location": [
      "Location is required"
    ]
  },
  "timestamp": "2024-01-15T12:10:00Z",
  "path": "/api/jobs"
}
```

---

## Convenciones y Buenas Prácticas

### 1️⃣ Código HTTP (Status Codes)

```php
200 OK              // GET, PATCH con éxito
201 Created         // POST con éxito (nuevo recurso creado)
204 No Content      // DELETE con éxito
400 Bad Request     // Solicitud malformada
401 Unauthorized    // Sin autenticación
403 Forbidden       // Autenticado pero sin permisos
404 Not Found       // Recurso no existe
422 Unprocessable Entity  // Validación o regla de negocio fallida
500 Internal Server Error // Error del servidor
```

### 2️⃣ Timestamps

Todos los timestamps se retornan en **ISO 8601** con timezone:

```json
{
  "created_at": "2024-01-15T10:30:00Z",
  "updated_at": "2024-01-15T10:30:00Z"
}
```

**No usar:**
- Unix timestamps (excepto internamente)
- Formatos locales (dependen de timezone del servidor)

### 3️⃣ Respuesta de Éxito vs Error

**Éxito (2xx):**
```json
{
  "id": 1,
  "title": "...",
  "status": "..."
}
```

**Error (4xx, 5xx):**
```json
{
  "error": "error_code",
  "message": "Descripción legible",
  "status": 422,
  "details": { },
  "timestamp": "2024-01-15T12:10:00Z"
}
```

### 4️⃣ Nombres de campos

- **snake_case** para JSON: `candidate_id`, `job_id`, `applied_at`
- **camelCase** nunca en respuestas REST (aunque PHP/Laravel internamente puede usarlo)

### 5️⃣ Paginación

Siempre incluir metadatos:

```json
{
  "data": [ ... ],
  "pagination": {
    "total": 100,
    "per_page": 10,
    "current_page": 1,
    "last_page": 10
  }
}
```

### 6️⃣ DTOs en Laravel

**Estructura de carpetas:**

```
app/
├── DTOs/
│   ├── External/
│   │   └── CandidateFromJsonPlaceholder.php
│   ├── Requests/
│   │   ├── StoreJobRequest.php
│   │   ├── UpdateJobRequest.php
│   │   ├── StoreApplicationRequest.php
│   │   └── UpdateApplicationStatusRequest.php
│   └── Responses/
│       ├── JobResponse.php
│       ├── JobListResponse.php
│       ├── ApplicationResponse.php
│       ├── ApplicationReportResponse.php
│       ├── CandidateResponse.php
│       ├── CandidateListResponse.php
│       └── ErrorResponse.php
```

### 7️⃣ Uso en Controllers

```php
public function store(Request $request)
{
    // 1. Validar (Laravel Form Request)
    $request->validate(StoreJobRequest::rules(), StoreJobRequest::messages());
    
    // 2. Convertir a DTO
    $jobDto = StoreJobRequest::fromRequest($request);
    
    // 3. Pasar al Service
    $job = $this->jobService->createJob($jobDto);
    
    // 4. Convertir a Response DTO
    $response = JobResponse::fromModel($job);
    
    // 5. Retornar JSON
    return response()->json($response->toArray(), 201);
}
```

### 8️⃣ Validación centralizada

Las reglas y mensajes viven en los DTOs:

```php
class StoreJobRequest
{
    public static function rules(): array { ... }
    public static function messages(): array { ... }
}
```

### 9️⃣ Auditoría y Logging

Todos los cambios importantes se registran automáticamente:

```php
// En ApplicationService->updateStatus()
// Se ejecuta trigger que inserta en application_status_history
INSERT INTO application_status_history 
  (application_id, old_status, new_status, changed_at)
VALUES (5, 'pending', 'accepted', NOW());
```

### 🔟 Caché

Datos de JSONPlaceholder se cachean 1 hora:

```php
Cache::remember('candidate.1', 3600, function () {
    return $httpClient->getCandidateById(1);
});
```

---

## Resumen Visual

```
╔════════════════════════════════════════════════════════════════╗
║         JOB BOARD API — DTOs & ROUTING                        ║
╠════════════════════════════════════════════════════════════════╣
║                                                                ║
║  CLIENT REQUEST                                               ║
║      ↓                                                          ║
║  CONTROLLER (recibe HTTP)                                      ║
║      ↓                                                          ║
║  VALIDATE + REQUEST DTO                                        ║
║      ↓                                                          ║
║  SERVICE (lógica de negocio)                                   ║
║      ↓                                                          ║
║  REPOSITORY (acceso a datos)                                   ║
║      ↓                                                          ║
║  DATABASE / EXTERNAL API                                       ║
║      ↓                                                          ║
║  RESPONSE DTO                                                  ║
║      ↓                                                          ║
║  JSON TO CLIENT                                                ║
║                                                                ║
╚════════════════════════════════════════════════════════════════╝

RICHARDSON MATURITY MODEL — LEVEL 2 ✅
✓ Múltiples recursos (jobs, applications, candidates)
✓ Múltiples verbos HTTP (GET, POST, PATCH, DELETE)
✓ Códigos HTTP apropiadospgos (201, 204, 422, etc.)
✓ URIs intuitivas y predecibles

ERRORES ESTANDARIZADOS ✅
✓ Estructura consistente para todos los errores
✓ Incluye error code, mensaje, status, detalles
✓ Referencia a reglas de negocio violadas
```

---

**Documento creado por Arquitecto Senior con especificaciones de DTOs, Routing y RMM Level 2** 🚀