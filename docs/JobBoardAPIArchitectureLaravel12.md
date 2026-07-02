# 🏗️ Arquitectura Job Board API — Laravel 12

**Arquitecto Backend Senior | Versión:** 1.0  
**Framework:** Laravel 12 | **Base de datos:** PostgreSQL 15

---

## 📋 Tabla de Contenidos

1. [Visión General](#visión-general)
2. [Diagrama de Arquitectura](#diagrama-de-arquitectura)
3. [Descripción de Capas](#descripción-de-capas)
4. [Componentes Detallados](#componentes-detallados)
5. [Estructura de Directorios](#estructura-de-directorios)
6. [Flujos de Ejemplo](#flujos-de-ejemplo)
7. [Implementación de Reglas de Negocio](#implementación-de-reglas-de-negocio)

---

## Visión General

La **Job Board API** es una aplicación REST que permite a empresas publicar ofertas de trabajo y a candidatos postular a ellas. La arquitectura sigue el patrón de **capas limpias (Clean Architecture)** con separación clara de responsabilidades:

- **Presentation Layer**: Controllers que reciben y responden peticiones HTTP
- **Application Layer**: Services que orquestan la lógica de negocio
- **Domain Layer**: Modelos y reglas de negocio
- **Infrastructure Layer**: Repositories, base de datos, clientes HTTP externos

---

## Diagrama de Arquitectura

```mermaid
graph TD
    A["👥 Client Layer<br/>Web / Mobile Apps"] 
    
    B["🌐 API Routes & Middleware<br/>routes/api.php<br/>Auth | CORS | Validation | Error Handling"]
    
    C["🎮 Controller Layer"]
    C1["JobController"]
    C2["ApplicationController"]
    C3["CandidateController"]
    
    D["⚙️ Service Layer - Business Logic"]
    D1["JobService<br/>CRUD, Search, Filter"]
    D2["ApplicationService<br/>Apply, Update Status<br/>RN-001 to RN-005"]
    D3["CandidateService<br/>Fetch from External"]
    
    E["🔄 Repository Pattern"]
    E1["JobRepository"]
    E2["ApplicationRepository"]
    
    F["🔌 External API Client"]
    F1["CandidateHttpClient"]
    
    G["💾 Persistence Layer"]
    G1["PostgreSQL<br/>Jobs, Applications<br/>Status History"]
    G2["JSONPlaceholder API<br/>Candidates Read-Only"]
    
    H["✅ Business Rules<br/>RN-001: Unique candidate per job<br/>RN-002: Only apply to open jobs<br/>RN-003: No change final status<br/>RN-004: Validate candidate exists<br/>RN-005: No revert to pending"]
    
    A --> B
    B --> C
    C --> C1
    C --> C2
    C --> C3
    C1 --> D
    C2 --> D
    C3 --> D
    D --> D1
    D --> D2
    D --> D3
    D1 --> E
    D2 --> E
    D3 --> F
    E --> E1
    E --> E2
    E1 --> G
    E2 --> G
    F1 --> G
    F --> F1
    G --> G1
    G --> G2
    D2 -.-> H
```

---

## Descripción de Capas

### 1️⃣ Client Layer (Capa de Cliente)

**Responsabilidad:** Consumidor final de la API

**Componentes:**
- Aplicaciones web (React, Vue, Angular)
- Aplicaciones móviles (iOS, Android)
- Clientes de escritorio
- Tools de testing (Postman, cURL)

**Nota:** Los clientes se comunican únicamente a través de peticiones HTTP/REST.

---

### 2️⃣ API Routes & Middleware (Puerta de Entrada)

**Responsabilidad:** Enrutamiento de peticiones y aplicación de políticas globales

**Archivo:** `routes/api.php`

**Endpoints principales:**

```
# Jobs
POST   /api/jobs                    → Crear oferta
GET    /api/jobs                    → Listar ofertas (con filtros y paginación)
GET    /api/jobs/{id}               → Obtener oferta
PATCH  /api/jobs/{id}               → Actualizar oferta
DELETE /api/jobs/{id}               → Eliminar oferta

# Applications
POST   /api/applications            → Postular a oferta
GET    /api/applications/{job_id}   → Listar postulaciones de una oferta (reporte)
PATCH  /api/applications/{id}/status → Cambiar estado de postulación

# Candidates
GET    /api/candidates              → Listar candidatos (de JSONPlaceholder)
GET    /api/candidates/{id}         → Obtener candidato
```

**Middleware asociado:**

- `auth:sanctum` — Autenticación con Laravel Sanctum
- `cors` — Cross-Origin Resource Sharing
- `throttle:60,1` — Rate limiting (60 requests/minuto)
- `request.logger` — Logging de peticiones
- Custom middleware de validación

**Ejemplo:**

```php
// routes/api.php
Route::middleware('auth:sanctum')->group(function () {
    // Jobs
    Route::apiResource('jobs', JobController::class);
    
    // Applications
    Route::post('applications', [ApplicationController::class, 'store']);
    Route::get('applications/{job_id}', [ApplicationController::class, 'index']);
    Route::patch('applications/{id}/status', [ApplicationController::class, 'updateStatus']);
    
    // Candidates
    Route::get('candidates', [CandidateController::class, 'index']);
    Route::get('candidates/{id}', [CandidateController::class, 'show']);
});
```

---

### 3️⃣ Controller Layer (Orquestadores de Peticiones)

**Responsabilidad:** Recibir peticiones HTTP, validar entrada, delegar a Services, formatear respuesta

**Controllers:**

#### **JobController**
Gestiona el CRUD de ofertas de trabajo.

```php
namespace App\Http\Controllers;

use App\Services\JobService;
use App\Http\Requests\StoreJobRequest;
use App\Http\Requests\UpdateJobRequest;

class JobController extends Controller
{
    public function __construct(private JobService $jobService) {}

    // Listar ofertas con filtros y paginación (FEAT-005)
    public function index(Request $request)
    {
        $filters = $request->only(['status', 'company', 'location']);
        $page = $request->get('page', 1);
        $perPage = $request->get('per_page', 10);
        
        $jobs = $this->jobService->searchJobs($filters, $page, $perPage);
        
        return response()->json($jobs);
    }

    // Crear oferta (FEAT-002)
    public function store(StoreJobRequest $request)
    {
        $job = $this->jobService->createJob($request->validated());
        
        return response()->json($job, 201);
    }

    // Obtener una oferta
    public function show($id)
    {
        $job = $this->jobService->getJob($id);
        
        return response()->json($job);
    }

    // Actualizar oferta
    public function update(UpdateJobRequest $request, $id)
    {
        $job = $this->jobService->updateJob($id, $request->validated());
        
        return response()->json($job);
    }

    // Eliminar oferta
    public function destroy($id)
    {
        $this->jobService->deleteJob($id);
        
        return response()->json(null, 204);
    }
}
```

#### **ApplicationController**
Gestiona postulaciones a ofertas.

```php
namespace App\Http\Controllers;

use App\Services\ApplicationService;
use App\Http\Requests\StoreApplicationRequest;
use App\Http\Requests\UpdateApplicationStatusRequest;

class ApplicationController extends Controller
{
    public function __construct(private ApplicationService $applicationService) {}

    // Listar postulaciones de una oferta (FEAT-006 - Reporte)
    public function index($jobId)
    {
        $applications = $this->applicationService->getApplicationsByJob($jobId);
        
        return response()->json($applications);
    }

    // Postular a una oferta (FEAT-003)
    public function store(StoreApplicationRequest $request)
    {
        $application = $this->applicationService->apply(
            $request->candidate_id,
            $request->job_id
        );
        
        return response()->json($application, 201);
    }

    // Cambiar estado de postulación (FEAT-004)
    public function updateStatus(UpdateApplicationStatusRequest $request, $id)
    {
        $application = $this->applicationService->updateStatus(
            $id,
            $request->status
        );
        
        return response()->json($application);
    }
}
```

#### **CandidateController**
Proxy a JSONPlaceholder — consulta candidatos en tiempo real.

```php
namespace App\Http\Controllers;

use App\Services\CandidateService;

class CandidateController extends Controller
{
    public function __construct(private CandidateService $candidateService) {}

    // Listar todos los candidatos
    public function index()
    {
        $candidates = $this->candidateService->getAllCandidates();
        
        return response()->json($candidates);
    }

    // Obtener candidato por ID
    public function show($id)
    {
        $candidate = $this->candidateService->getCandidateById($id);
        
        return response()->json($candidate);
    }
}
```

**Request Validation Classes:**

```php
// app/Http/Requests/StoreJobRequest.php
namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class StoreJobRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true; // Empresas autenticadas pueden crear
    }

    public function rules(): array
    {
        return [
            'title' => 'required|string|max:255',
            'description' => 'required|string',
            'company' => 'required|string|max:255',
            'location' => 'required|string|max:255',
            'status' => 'nullable|in:open,closed',
        ];
    }
}

// app/Http/Requests/StoreApplicationRequest.php
namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

class StoreApplicationRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true; // Candidatos autenticados pueden postular
    }

    public function rules(): array
    {
        return [
            'candidate_id' => 'required|integer|exists:jsonplaceholder',
            'job_id' => 'required|integer|exists:jobs,id',
        ];
    }
}
```

---

### 4️⃣ Service Layer (Lógica de Negocio)

**Responsabilidad:** Implementar la lógica de negocio, orquestar Repositories y servicios externos, validar reglas

**Este es el corazón de la aplicación.** Aquí viven todas las reglas de negocio (RN-001 a RN-005).

#### **JobService**

```php
namespace App\Services;

use App\Repositories\Contracts\JobRepositoryInterface;
use Illuminate\Pagination\Paginator;

class JobService
{
    public function __construct(
        private JobRepositoryInterface $jobRepository
    ) {}

    /**
     * FEAT-005: Búsqueda y filtros de ofertas con paginación
     */
    public function searchJobs(array $filters, int $page = 1, int $perPage = 10): Paginator
    {
        return $this->jobRepository->searchWithFilters($filters, $page, $perPage);
    }

    /**
     * FEAT-002: CRUD de ofertas
     */
    public function createJob(array $data): array
    {
        $job = $this->jobRepository->create($data);
        
        return $job->toArray();
    }

    public function getJob(int $id): array
    {
        $job = $this->jobRepository->find($id);
        
        if (!$job) {
            throw new \Exception('Job not found', 404);
        }
        
        return $job->toArray();
    }

    public function updateJob(int $id, array $data): array
    {
        $job = $this->jobRepository->update($id, $data);
        
        return $job->toArray();
    }

    public function deleteJob(int $id): void
    {
        $this->jobRepository->delete($id);
    }
}
```

#### **ApplicationService** ⭐ Donde se validan TODAS las reglas de negocio

```php
namespace App\Services;

use App\Repositories\Contracts\ApplicationRepositoryInterface;
use App\Repositories\Contracts\JobRepositoryInterface;
use App\Exceptions\InvalidApplicationException;
use App\Exceptions\CandidateNotFoundException;

class ApplicationService
{
    public function __construct(
        private ApplicationRepositoryInterface $applicationRepository,
        private JobRepositoryInterface $jobRepository,
        private CandidateService $candidateService
    ) {}

    /**
     * FEAT-003: Aplicar a una oferta
     * Valida RN-001, RN-002, RN-004
     */
    public function apply(int $candidateId, int $jobId): array
    {
        // RN-004: Validar candidato existe en JSONPlaceholder
        try {
            $candidate = $this->candidateService->getCandidateById($candidateId);
        } catch (\Exception $e) {
            throw new CandidateNotFoundException(
                "Candidate {$candidateId} not found in JSONPlaceholder"
            );
        }

        // RN-002: Validar oferta está abierta
        $job = $this->jobRepository->find($jobId);
        if (!$job || $job->status !== 'open') {
            throw new InvalidApplicationException(
                "Cannot apply to a closed job (RN-002)"
            );
        }

        // RN-001: Validar candidato no postule 2 veces a la misma oferta
        $existingApplication = $this->applicationRepository
            ->findByCandidate($candidateId, $jobId);
        
        if ($existingApplication) {
            throw new InvalidApplicationException(
                "Candidate already applied to this job (RN-001)"
            );
        }

        // Crear postulación
        $application = $this->applicationRepository->create([
            'candidate_id' => $candidateId,
            'job_id' => $jobId,
            'status' => 'pending',
        ]);

        return $application->toArray();
    }

    /**
     * FEAT-004: Cambiar estado de postulación
     * Valida RN-003, RN-005
     */
    public function updateStatus(int $applicationId, string $newStatus): array
    {
        // Validaciones
        $allowed = ['pending', 'accepted', 'rejected'];
        if (!in_array($newStatus, $allowed)) {
            throw new InvalidApplicationException(
                "Invalid status: {$newStatus}"
            );
        }

        $application = $this->applicationRepository->find($applicationId);
        if (!$application) {
            throw new \Exception('Application not found', 404);
        }

        // RN-003: No cambiar estado si ya es final (accepted o rejected)
        if (in_array($application->status, ['accepted', 'rejected'])) {
            throw new InvalidApplicationException(
                "Cannot change status of a finalized application (RN-003)"
            );
        }

        // RN-005: No volver a pending
        if ($newStatus === 'pending' && $application->status !== 'pending') {
            throw new InvalidApplicationException(
                "Cannot revert to pending status (RN-005)"
            );
        }

        // Actualizar
        $application = $this->applicationRepository->update($applicationId, [
            'status' => $newStatus,
        ]);

        return $application->toArray();
    }

    /**
     * FEAT-006: Reporte de postulaciones por oferta
     */
    public function getApplicationsByJob(int $jobId): array
    {
        return $this->applicationRepository->getReportByJob($jobId);
    }
}
```

#### **CandidateService**

```php
namespace App\Services;

use App\Clients\CandidateHttpClient;
use Illuminate\Support\Facades\Cache;

class CandidateService
{
    private const CACHE_TTL = 3600; // 1 hora

    public function __construct(
        private CandidateHttpClient $httpClient
    ) {}

    /**
     * FEAT-001: Cliente HTTP del servicio de candidatos
     * Consulta JSONPlaceholder y cachea resultados
     */
    public function getCandidateById(int $id): array
    {
        $cacheKey = "candidate.{$id}";
        
        return Cache::remember(
            $cacheKey,
            self::CACHE_TTL,
            fn () => $this->httpClient->getCandidateById($id)
        );
    }

    public function getAllCandidates(): array
    {
        return Cache::remember(
            'candidates.all',
            self::CACHE_TTL,
            fn () => $this->httpClient->getAllCandidates()
        );
    }

    /**
     * Valida que un candidato existe (usado por ApplicationService)
     */
    public function validateCandidate(int $id): bool
    {
        try {
            $this->getCandidateById($id);
            return true;
        } catch (\Exception $e) {
            return false;
        }
    }
}
```

---

### 5️⃣ Repository Pattern (Acceso a Datos)

**Responsabilidad:** Abstraer la lógica de acceso a datos de la base de datos

**Ventajas:**
- Desacoplamiento: Services no conocen detalles de BD
- Testabilidad: Fácil mockear Repositories en tests
- Mantenibilidad: Cambios en BD no afectan Services

#### **Interfaces**

```php
// app/Repositories/Contracts/JobRepositoryInterface.php
namespace App\Repositories\Contracts;

interface JobRepositoryInterface
{
    public function find(int $id): ?object;
    public function all(): array;
    public function create(array $data): object;
    public function update(int $id, array $data): object;
    public function delete(int $id): void;
    public function searchWithFilters(array $filters, int $page, int $perPage);
}

// app/Repositories/Contracts/ApplicationRepositoryInterface.php
namespace App\Repositories\Contracts;

interface ApplicationRepositoryInterface
{
    public function find(int $id): ?object;
    public function create(array $data): object;
    public function update(int $id, array $data): object;
    public function findByCandidate(int $candidateId, int $jobId): ?object;
    public function getReportByJob(int $jobId): array;
}
```

#### **Implementaciones Eloquent**

```php
// app/Repositories/Eloquent/JobRepository.php
namespace App\Repositories\Eloquent;

use App\Models\Job;
use App\Repositories\Contracts\JobRepositoryInterface;

class JobRepository implements JobRepositoryInterface
{
    public function find(int $id): ?Job
    {
        return Job::find($id);
    }

    public function all(): array
    {
        return Job::all()->toArray();
    }

    public function create(array $data): Job
    {
        return Job::create($data);
    }

    public function update(int $id, array $data): Job
    {
        $job = Job::findOrFail($id);
        $job->update($data);
        return $job;
    }

    public function delete(int $id): void
    {
        Job::destroy($id);
    }

    public function searchWithFilters(array $filters, int $page = 1, int $perPage = 10)
    {
        $query = Job::query();

        if (isset($filters['status'])) {
            $query->where('status', $filters['status']);
        }

        if (isset($filters['company'])) {
            $query->where('company', 'ilike', "%{$filters['company']}%");
        }

        if (isset($filters['location'])) {
            $query->where('location', 'ilike', "%{$filters['location']}%");
        }

        return $query
            ->orderBy('created_at', 'desc')
            ->paginate($perPage, ['*'], 'page', $page);
    }
}

// app/Repositories/Eloquent/ApplicationRepository.php
namespace App\Repositories\Eloquent;

use App\Models\Application;
use App\Repositories\Contracts\ApplicationRepositoryInterface;

class ApplicationRepository implements ApplicationRepositoryInterface
{
    public function find(int $id): ?Application
    {
        return Application::find($id);
    }

    public function create(array $data): Application
    {
        return Application::create($data);
    }

    public function update(int $id, array $data): Application
    {
        $application = Application::findOrFail($id);
        $application->update($data);
        return $application;
    }

    public function findByCandidate(int $candidateId, int $jobId): ?Application
    {
        return Application::where('candidate_id', $candidateId)
            ->where('job_id', $jobId)
            ->first();
    }

    public function getReportByJob(int $jobId): array
    {
        return Application::where('job_id', $jobId)
            ->select('id', 'candidate_id', 'status', 'applied_at', 'updated_at')
            ->orderBy('applied_at', 'desc')
            ->get()
            ->toArray();
    }
}
```

#### **Service Provider (Binding)**

```php
// app/Providers/RepositoryServiceProvider.php
namespace App\Providers;

use Illuminate\Support\ServiceProvider;
use App\Repositories\Contracts\JobRepositoryInterface;
use App\Repositories\Contracts\ApplicationRepositoryInterface;
use App\Repositories\Eloquent\JobRepository;
use App\Repositories\Eloquent\ApplicationRepository;

class RepositoryServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        $this->app->bind(
            JobRepositoryInterface::class,
            JobRepository::class
        );

        $this->app->bind(
            ApplicationRepositoryInterface::class,
            ApplicationRepository::class
        );
    }
}
```

---

### 6️⃣ External API Client (Cliente HTTP)

**Responsabilidad:** Encapsular las llamadas a servicios externos (JSONPlaceholder)

```php
// app/Clients/CandidateHttpClient.php
namespace App\Clients;

use Illuminate\Support\Facades\Http;
use Illuminate\Http\Client\Response;

class CandidateHttpClient
{
    private string $baseUrl = 'https://jsonplaceholder.typicode.com';

    /**
     * FEAT-001: Cliente HTTP del servicio de candidatos
     */
    public function getCandidateById(int $id): array
    {
        $response = Http::timeout(10)->get(
            "{$this->baseUrl}/users/{$id}"
        );

        if ($response->failed()) {
            throw new \Exception(
                "Failed to fetch candidate {$id}: {$response->status()}"
            );
        }

        return $response->json();
    }

    public function getAllCandidates(): array
    {
        $response = Http::timeout(10)->get(
            "{$this->baseUrl}/users"
        );

        if ($response->failed()) {
            throw new \Exception(
                "Failed to fetch candidates: {$response->status()}"
            );
        }

        return $response->json();
    }
}
```

---

### 7️⃣ Models (Eloquent ORM)

```php
// app/Models/Job.php
namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class Job extends Model
{
    protected $fillable = [
        'title',
        'description',
        'company',
        'location',
        'status',
    ];

    protected $casts = [
        'created_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    public function applications()
    {
        return $this->hasMany(Application::class);
    }
}

// app/Models/Application.php
namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class Application extends Model
{
    protected $fillable = [
        'candidate_id',
        'job_id',
        'status',
    ];

    protected $casts = [
        'applied_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    public function job()
    {
        return $this->belongsTo(Job::class);
    }
}
```

---

### 8️⃣ Persistence Layer (Base de Datos)

**PostgreSQL 15** almacena:

- **jobs** — Ofertas de trabajo
- **applications** — Postulaciones
- **application_status_history** — Auditoría de cambios de estado

Las reglas de negocio se refuerzan con:
- **Constraints SQL** (UNIQUE, CHECK, FOREIGN KEY)
- **Triggers** (para validaciones y auditoría)
- **Índices** (para rendimiento)

Ver [Database_Spec.md](./Database_Spec.md) para detalles completos.

---

## Estructura de Directorios

```
job-board-api/
├── app/
│   ├── Http/
│   │   ├── Controllers/
│   │   │   ├── JobController.php
│   │   │   ├── ApplicationController.php
│   │   │   └── CandidateController.php
│   │   ├── Requests/
│   │   │   ├── StoreJobRequest.php
│   │   │   ├── UpdateJobRequest.php
│   │   │   ├── StoreApplicationRequest.php
│   │   │   └── UpdateApplicationStatusRequest.php
│   │   └── Middleware/
│   │       ├── EnsureCompanyAuthorized.php
│   │       └── LogApiRequests.php
│   │
│   ├── Services/
│   │   ├── JobService.php
│   │   ├── ApplicationService.php
│   │   └── CandidateService.php
│   │
│   ├── Repositories/
│   │   ├── Contracts/
│   │   │   ├── JobRepositoryInterface.php
│   │   │   └── ApplicationRepositoryInterface.php
│   │   └── Eloquent/
│   │       ├── JobRepository.php
│   │       └── ApplicationRepository.php
│   │
│   ├── Clients/
│   │   └── CandidateHttpClient.php
│   │
│   ├── Models/
│   │   ├── Job.php
│   │   └── Application.php
│   │
│   ├── Exceptions/
│   │   ├── InvalidApplicationException.php
│   │   └── CandidateNotFoundException.php
│   │
│   └── Providers/
│       ├── RepositoryServiceProvider.php
│       └── AppServiceProvider.php
│
├── database/
│   ├── migrations/
│   │   ├── 2024_01_10_create_jobs_table.php
│   │   ├── 2024_01_10_create_applications_table.php
│   │   └── 2024_01_10_create_application_status_history_table.php
│   │
│   └── seeders/
│       ├── DatabaseSeeder.php
│       └── JobBoardSeeder.php
│
├── routes/
│   └── api.php
│
├── tests/
│   ├── Feature/
│   │   ├── JobControllerTest.php
│   │   └── ApplicationControllerTest.php
│   └── Unit/
│       ├── Services/
│       │   ├── JobServiceTest.php
│       │   └── ApplicationServiceTest.php
│       └── Repositories/
│           └── JobRepositoryTest.php
│
├── config/
│   └── services.php
│
└── ...
```

---

## Flujos de Ejemplo

### Flujo 1: Crear una oferta de trabajo

```
1. POST /api/jobs
   Body: { title, description, company, location }
   ↓
2. JobController->store(StoreJobRequest $request)
   Valida entrada mediante FormRequest
   ↓
3. JobService->createJob($data)
   Orquesta lógica (podría validar empresa autorizada)
   ↓
4. JobRepository->create($data)
   INSERT INTO jobs (...)
   ↓
5. Response 201 Created
   { id, title, company, status: 'open', created_at }
```

### Flujo 2: Postular a una oferta (el más complejo)

```
1. POST /api/applications
   Body: { candidate_id, job_id }
   ↓
2. ApplicationController->store(StoreApplicationRequest $request)
   Valida que job_id existe
   ↓
3. ApplicationService->apply($candidateId, $jobId)
   
   a) RN-004: CandidateService->getCandidateById($candidateId)
      → HTTP GET https://jsonplaceholder.typicode.com/users/{id}
      Si no existe: throw CandidateNotFoundException
   
   b) RN-002: JobRepository->find($jobId)
      Si status != 'open': throw InvalidApplicationException
   
   c) RN-001: ApplicationRepository->findByCandidate($candidateId, $jobId)
      Si existe: throw InvalidApplicationException (ya postulo)
   
   d) Crear postulación: ApplicationRepository->create(...)
      INSERT INTO applications (candidate_id, job_id, status='pending')
      ↓
4. Trigger trg_validate_job_open:
   Valida nuevamente que job.status = 'open'
   ↓
5. Response 201 Created
   { id, candidate_id, job_id, status: 'pending', applied_at }
```

### Flujo 3: Cambiar estado de postulación

```
1. PATCH /api/applications/{id}/status
   Body: { status: 'accepted' | 'rejected' }
   ↓
2. ApplicationController->updateStatus(Request $request, $id)
   Valida que status es válido
   ↓
3. ApplicationService->updateStatus($id, $newStatus)
   
   a) RN-003: Si application.status IN ('accepted', 'rejected')
      → throw InvalidApplicationException
   
   b) RN-005: Si $newStatus == 'pending' y current != 'pending'
      → throw InvalidApplicationException
   
   c) ApplicationRepository->update($id, { status: $newStatus })
      ↓
4. Trigger trg_validate_status_change:
   Ejecuta validaciones de negocio
   Actualiza updated_at = NOW()
   ↓
5. Trigger trg_log_status_change:
   INSERT INTO application_status_history (application_id, old_status, new_status)
   Auditoría automática
   ↓
6. Response 200 OK
   { id, candidate_id, job_id, status: 'accepted', updated_at }
```

### Flujo 4: Listar postulaciones de una oferta (Reporte)

```
1. GET /api/applications/{job_id}
   ↓
2. ApplicationController->index($jobId)
   ↓
3. ApplicationService->getApplicationsByJob($jobId)
   ↓
4. ApplicationRepository->getReportByJob($jobId)
   SELECT * FROM applications WHERE job_id = ?
   ORDER BY applied_at DESC
   ↓
5. Response 200 OK
   {
     total: 4,
     pending: 2,
     accepted: 1,
     rejected: 1,
     applications: [
       { id, candidate_id, status, applied_at },
       ...
     ]
   }
```

---

## Implementación de Reglas de Negocio

| Regla | Dónde se valida | Cómo |
|-------|-----------------|------|
| **RN-001** | ApplicationService->apply() + Database | Lógica en Service + UNIQUE(candidate_id, job_id) constraint |
| **RN-002** | ApplicationService->apply() + Database | Service chequea job.status == 'open' + Trigger valida |
| **RN-003** | ApplicationService->updateStatus() + Database | Service chequea status anterior + Trigger bloquea |
| **RN-004** | ApplicationService->apply() | HTTP call a JSONPlaceholder, si falla lanza excepción |
| **RN-005** | ApplicationService->updateStatus() + Database | Service bloquea NEW.status == 'pending' si OLD != 'pending' + Trigger |

**Filosofía:** Las validaciones críticas se hacen en **dos lugares**:
1. **Service Layer** — Control de lógica, mejores mensajes de error
2. **Database** — Integridad de datos, último recurso contra bugs

---

## Manejo de Errores (FEAT-007)

```php
// app/Exceptions/Handler.php
namespace App\Exceptions;

use Illuminate\Foundation\Exceptions\Handler as ExceptionHandler;

class Handler extends ExceptionHandler
{
    public function register(): void
    {
        $this->reportable(function (Throwable $e) {
            // Log error
        });

        $this->renderable(function (CandidateNotFoundException $e, $request) {
            return response()->json([
                'error' => 'Candidate not found',
                'message' => $e->getMessage(),
            ], 404);
        });

        $this->renderable(function (InvalidApplicationException $e, $request) {
            return response()->json([
                'error' => 'Invalid application',
                'message' => $e->getMessage(),
            ], 422);
        });
    }
}
```

---

## Checklist de Implementación

- [ ] Crear migraciones (jobs, applications, audit)
- [ ] Crear Models (Job, Application)
- [ ] Crear Repositories e interfaces
- [ ] Crear Services con lógica de negocio
- [ ] Crear Controllers
- [ ] Crear Form Requests para validación
- [ ] Crear Exceptions personalizadas
- [ ] Configurar Service Provider para inyección de dependencias
- [ ] Crear rutas en `routes/api.php`
- [ ] Implementar Middleware de autenticación
- [ ] Crear tests (Unit + Feature)
- [ ] Documentar con Swagger/OpenAPI
- [ ] Deployar en environment

---

**Creado con Arquitectura Limpia y Laravel 12** 🚀