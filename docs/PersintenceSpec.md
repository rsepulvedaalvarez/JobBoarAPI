# 🗄️ Persistencia en Laravel 12 — Job Board API

**Arquitecto SQL & PHP:** Senior Backend Developer  
**Framework:** Laravel 12 | **Base de datos:** PostgreSQL 15  
**Versión:** 1.0 | **Fecha:** 2025-2026

---

## 📋 Tabla de Contenidos

1. [Introducción](#introducción)
2. [Arquitectura de Persistencia](#arquitectura-de-persistencia)
3. [Migrations](#migrations)
4. [Eloquent Models](#eloquent-models)
5. [Relaciones](#relaciones)
6. [Accessors y Mutators (Attributes API)](#accessors-y-mutators-attributes-api)
7. [Query Scopes](#query-scopes)
8. [Casting y Type Mapping](#casting-y-type-mapping)
9. [Model Observers (Auditoría)](#model-observers-auditoría)
10. [Factories](#factories)
11. [Seeders](#seeders)
12. [Best Practices Laravel 12](#best-practices-laravel-12)
13. [Comandos Artisan](#comandos-artisan)

---

## Introducción

Este documento especifica la capa de persistencia completa para **Job Board API** usando **Laravel 12** (release February 24, 2025).

**Stack:**
- Laravel 12.x (PHP 8.2+)
- Eloquent ORM
- PostgreSQL 15
- Migrations con Schema Builder
- Factories para testing
- Seeders para población inicial

**Cambios respecto a Laravel 11:**
- ✅ No breaking changes (upgrade directo)
- ✅ Mejor soporte para Attributes API
- ✅ Migraciones más seguras con rollback mejorado
- ✅ Eager loading strictness opcional
- ✅ Type mapping automático

---

## Arquitectura de Persistencia

```
┌─────────────────────────────────────────────────────────┐
│  Application Layer (Services, Controllers)              │
└────────────────────┬────────────────────────────────────┘
                     │
                     ↓
┌─────────────────────────────────────────────────────────┐
│  Eloquent Models (ORM)                                  │
│  ├─ Job.php                                              │
│  ├─ Application.php                                      │
│  └─ ApplicationStatusHistory.php                         │
└────────────────────┬────────────────────────────────────┘
                     │
                     ↓
┌─────────────────────────────────────────────────────────┐
│  Migrations (Schema Builder)                            │
│  ├─ CreateJobsTable                                      │
│  ├─ CreateApplicationsTable                              │
│  └─ CreateApplicationStatusHistoryTable                  │
└────────────────────┬────────────────────────────────────┘
                     │
                     ↓
┌─────────────────────────────────────────────────────────┐
│  PostgreSQL 15 Database                                 │
│  ├─ jobs                                                 │
│  ├─ applications                                         │
│  └─ application_status_history                           │
└─────────────────────────────────────────────────────────┘
```

---

## Migrations

Las migraciones definen el schema de la base de datos. Deben ser **idempotentes** y tener métodos `up()` y `down()`.

### Migration 1: Crear tabla `jobs`

**Archivo:** `database/migrations/2024_01_10_create_jobs_table.php`

```php
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     * Crea la tabla de ofertas de trabajo (FEAT-002)
     */
    public function up(): void
    {
        Schema::create('jobs', function (Blueprint $table) {
            // Identificador y timestamps
            $table->id();
            
            // Datos de la oferta
            $table->string('title', 255)->comment('Título del puesto');
            $table->text('description')->comment('Descripción completa');
            $table->string('company', 255)->comment('Nombre de la empresa');
            $table->string('location', 255)->comment('Ubicación o modalidad');
            
            // Estado de la oferta (RN-002)
            $table->enum('status', ['open', 'closed'])
                ->default('open')
                ->comment('Estado: open (aceptando postulaciones) | closed (cerrada)');
            
            // Auditoría
            $table->timestampTz('created_at')->useCurrent();
            $table->timestampTz('updated_at')->useCurrent()->useCurrentOnUpdate();
            
            // Índices para optimización
            $table->index('status');
            $table->index('company');
            $table->index('created_at');
        });

        // Documentar la tabla
        DB::statement("COMMENT ON TABLE jobs IS 'Ofertas de trabajo publicadas (FEAT-002)'");
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('jobs');
    }
};
```

**Explicación:**
- `id()` → Auto-incrementing BIGINT PRIMARY KEY
- `string(255)` → VARCHAR(255)
- `text()` → TEXT para contenido largo
- `enum()` → PostgreSQL ENUM (type-safe)
- `timestampTz()` → TIMESTAMP WITH TIMEZONE
- `useCurrent()` → DEFAULT NOW() en DB
- `index()` → B-tree índices para búsqueda rápida

---

### Migration 2: Crear tabla `applications`

**Archivo:** `database/migrations/2024_01_10_create_applications_table.php`

```php
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     * Crea la tabla de postulaciones (FEAT-003, FEAT-004)
     */
    public function up(): void
    {
        Schema::create('applications', function (Blueprint $table) {
            // Identificador
            $table->id();
            
            // Referencias
            $table->unsignedBigInteger('candidate_id')
                ->comment('ID del candidato (JSONPlaceholder, no almacenado)');
            
            $table->foreignId('job_id')
                ->constrained('jobs')
                ->onDelete('cascade')
                ->comment('Referencia a oferta (cascada al eliminar)');
            
            // Estado de postulación (RN-003, RN-005)
            $table->enum('status', ['pending', 'accepted', 'rejected'])
                ->default('pending')
                ->comment('pending (en revisión) | accepted (aceptado) | rejected (rechazado)');
            
            // Auditoría
            $table->timestampTz('applied_at')->useCurrent()
                ->comment('Fecha de postulación');
            $table->timestampTz('updated_at')->useCurrent()->useCurrentOnUpdate()
                ->comment('Fecha de último cambio de estado');
            
            // Constraints de reglas de negocio
            // RN-001: Un candidato solo puede postular una vez a la misma oferta
            $table->unique(['candidate_id', 'job_id'])
                ->comment('RN-001: Unicidad por candidato y oferta');
            
            // Índices
            $table->index('job_id');
            $table->index('candidate_id');
            $table->index('status');
            $table->index('applied_at');
            $table->index('updated_at');
        });

        DB::statement("COMMENT ON TABLE applications IS 'Postulaciones de candidatos a ofertas (FEAT-003, FEAT-004)'");
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('applications');
    }
};
```

**Explicación:**
- `unsignedBigInteger()` → BIGINT UNSIGNED (no se almacenan candidatos localmente)
- `foreignId()` → Shortcut para crear FK + índice automático
- `constrained('jobs')` → Automáticamente busca `jobs.id`
- `onDelete('cascade')` → Si se elimina una oferta, elimina sus postulaciones
- `unique(['candidate_id', 'job_id'])` → RN-001

---

### Migration 3: Crear tabla `application_status_history` (Auditoría)

**Archivo:** `database/migrations/2024_01_10_create_application_status_history_table.php`

```php
<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    /**
     * Run the migrations.
     * Tabla de auditoría para registrar cambios de estado
     */
    public function up(): void
    {
        Schema::create('application_status_history', function (Blueprint $table) {
            $table->id();
            
            // Referencia a postulación
            $table->foreignId('application_id')
                ->constrained('applications')
                ->onDelete('cascade')
                ->comment('Referencia a postulación');
            
            // Estados anterior y nuevo
            $table->enum('old_status', ['pending', 'accepted', 'rejected'])->nullable()
                ->comment('Estado anterior (NULL en primera inserción)');
            
            $table->enum('new_status', ['pending', 'accepted', 'rejected'])
                ->comment('Estado nuevo');
            
            // Timestamp y razón (opcional)
            $table->timestampTz('changed_at')->useCurrent()
                ->comment('Cuándo ocurrió el cambio');
            
            $table->string('reason', 500)->nullable()
                ->comment('Motivo opcional (ej: "Entrevista completada")');
            
            // Índices
            $table->index('application_id');
            $table->index('changed_at');
        });

        DB::statement("COMMENT ON TABLE application_status_history IS 'Auditoría de cambios de estado (para RN-003, RN-005)'");
    }

    /**
     * Reverse the migrations.
     */
    public function down(): void
    {
        Schema::dropIfExists('application_status_history');
    }
};
```

---

## Eloquent Models

Los modelos Eloquent representan las tablas y sus relaciones.

### Model: Job

**Archivo:** `app/Models/Job.php`

```php
<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Casts\Attribute;
use Carbon\Carbon;

/**
 * @property-read int $id
 * @property string $title
 * @property string $description
 * @property string $company
 * @property string $location
 * @property string $status (open|closed)
 * @property Carbon $created_at
 * @property Carbon $updated_at
 * @property-read \Illuminate\Database\Eloquent\Collection|Application[] $applications
 */
class Job extends Model
{
    /**
     * Estados permitidos para una oferta
     */
    public const STATUS_OPEN = 'open';
    public const STATUS_CLOSED = 'closed';
    
    public const STATUSES = [
        self::STATUS_OPEN,
        self::STATUS_CLOSED,
    ];

    /**
     * Tabla asociada
     */
    protected $table = 'jobs';

    /**
     * Atributos asignables (mass assignment)
     * IMPORTANTE: Solo estos campos pueden ser asignados con create() o update()
     */
    protected $fillable = [
        'title',
        'description',
        'company',
        'location',
        'status',
    ];

    /**
     * Casting de tipos
     * Laravel 12 mapea automáticamente tipos de BD a PHP
     */
    protected $casts = [
        'status' => 'string',              // Enum en BD → string en PHP
        'created_at' => 'datetime',        // TIMESTAMP → Carbon
        'updated_at' => 'datetime',
    ];

    /**
     * Relación: Una oferta tiene muchas postulaciones
     * Eager load con: Job::with('applications')->get()
     */
    public function applications(): HasMany
    {
        return $this->hasMany(Application::class);
    }

    /**
     * Scope: Oferta está abierta
     * Uso: Job::open()->get()
     */
    public function scopeOpen($query)
    {
        return $query->where('status', self::STATUS_OPEN);
    }

    /**
     * Scope: Oferta está cerrada
     * Uso: Job::closed()->get()
     */
    public function scopeClosed($query)
    {
        return $query->where('status', self::STATUS_CLOSED);
    }

    /**
     * Scope: Filtrar por empresa
     * Uso: Job::byCompany('TechCorp')->get()
     */
    public function scopeByCompany($query, string $company)
    {
        return $query->where('company', 'ilike', "%{$company}%");
    }

    /**
     * Scope: Filtrar por ubicación
     * Uso: Job::byLocation('Remote')->get()
     */
    public function scopeByLocation($query, string $location)
    {
        return $query->where('location', 'ilike', "%{$location}%");
    }

    /**
     * Scope: Ordenar por más reciente
     * Uso: Job::recent()->get()
     */
    public function scopeRecent($query)
    {
        return $query->orderBy('created_at', 'desc');
    }

    /**
     * Scope: Búsqueda global en título y descripción
     * Uso: Job::search('developer')->get()
     */
    public function scopeSearch($query, string $term)
    {
        return $query->where('title', 'ilike', "%{$term}%")
                    ->orWhere('description', 'ilike', "%{$term}%");
    }

    /**
     * Scope: Óptimización para lista
     * Eager load relaciones comunes
     */
    public function scopeForList($query)
    {
        return $query->with('applications')
                    ->recent();
    }

    /**
     * Validar que el estado sea válido
     */
    public function isOpen(): bool
    {
        return $this->status === self::STATUS_OPEN;
    }

    public function isClosed(): bool
    {
        return $this->status === self::STATUS_CLOSED;
    }

    /**
     * Contar postulaciones activas
     */
    public function getPendingApplicationsCount(): int
    {
        return $this->applications()
                    ->where('status', 'pending')
                    ->count();
    }

    public function getAcceptedApplicationsCount(): int
    {
        return $this->applications()
                    ->where('status', 'accepted')
                    ->count();
    }

    public function getRejectedApplicationsCount(): int
    {
        return $this->applications()
                    ->where('status', 'rejected')
                    ->count();
    }
}
```

---

### Model: Application

**Archivo:** `app/Models/Application.php`

```php
<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Carbon\Carbon;

/**
 * @property-read int $id
 * @property int $candidate_id (JSONPlaceholder)
 * @property int $job_id
 * @property string $status (pending|accepted|rejected)
 * @property Carbon $applied_at
 * @property Carbon $updated_at
 * @property-read Job $job
 * @property-read \Illuminate\Database\Eloquent\Collection|ApplicationStatusHistory[] $statusHistory
 */
class Application extends Model
{
    /**
     * Estados permitidos para postulación
     */
    public const STATUS_PENDING = 'pending';
    public const STATUS_ACCEPTED = 'accepted';
    public const STATUS_REJECTED = 'rejected';
    
    public const STATUSES = [
        self::STATUS_PENDING,
        self::STATUS_ACCEPTED,
        self::STATUS_REJECTED,
    ];
    
    /**
     * Estados finales (no se pueden cambiar)
     */
    public const FINAL_STATUSES = [
        self::STATUS_ACCEPTED,
        self::STATUS_REJECTED,
    ];

    /**
     * Tabla asociada
     */
    protected $table = 'applications';

    /**
     * Atributos asignables
     */
    protected $fillable = [
        'candidate_id',
        'job_id',
        'status',
    ];

    /**
     * Casting
     */
    protected $casts = [
        'candidate_id' => 'integer',
        'job_id' => 'integer',
        'status' => 'string',
        'applied_at' => 'datetime',
        'updated_at' => 'datetime',
    ];

    /**
     * Relación: Una postulación pertenece a una oferta
     * Eager load con: Application::with('job')->get()
     */
    public function job(): BelongsTo
    {
        return $this->belongsTo(Job::class);
    }

    /**
     * Relación: Historial de cambios de estado
     * Eager load con: Application::with('statusHistory')->get()
     */
    public function statusHistory(): HasMany
    {
        return $this->hasMany(ApplicationStatusHistory::class)
                    ->orderBy('changed_at', 'desc');
    }

    /**
     * Scope: Postulaciones pendientes
     * Uso: Application::pending()->get()
     */
    public function scopePending($query)
    {
        return $query->where('status', self::STATUS_PENDING);
    }

    /**
     * Scope: Postulaciones aceptadas
     */
    public function scopeAccepted($query)
    {
        return $query->where('status', self::STATUS_ACCEPTED);
    }

    /**
     * Scope: Postulaciones rechazadas
     */
    public function scopeRejected($query)
    {
        return $query->where('status', self::STATUS_REJECTED);
    }

    /**
     * Scope: Postulaciones finalizadas
     * Usado para RN-003: No cambiar estado si es final
     */
    public function scopeFinalized($query)
    {
        return $query->whereIn('status', self::FINAL_STATUSES);
    }

    /**
     * Scope: Postulaciones de una oferta
     * Uso: Application::forJob(1)->get()
     */
    public function scopeForJob($query, int $jobId)
    {
        return $query->where('job_id', $jobId);
    }

    /**
     * Scope: Postulaciones de un candidato
     * Uso: Application::byCandidate(5)->get()
     */
    public function scopeByCandidate($query, int $candidateId)
    {
        return $query->where('candidate_id', $candidateId);
    }

    /**
     * Scope: Ordenar por más reciente
     */
    public function scopeRecent($query)
    {
        return $query->orderBy('applied_at', 'desc');
    }

    /**
     * Scope: Óptimización para lista
     */
    public function scopeForList($query)
    {
        return $query->with(['job', 'statusHistory'])
                    ->recent();
    }

    /**
     * Validar si la postulación está en estado final (RN-003)
     */
    public function isFinalized(): bool
    {
        return in_array($this->status, self::FINAL_STATUSES, strict: true);
    }

    /**
     * Validar si está pendiente
     */
    public function isPending(): bool
    {
        return $this->status === self::STATUS_PENDING;
    }

    /**
     * Validar si está aceptada
     */
    public function isAccepted(): bool
    {
        return $this->status === self::STATUS_ACCEPTED;
    }

    /**
     * Cambiar a estado aceptado
     * Crea registro en historial automáticamente (Observer)
     */
    public function accept(?string $reason = null): void
    {
        if ($this->isFinalized()) {
            throw new \Exception('Cannot accept a finalized application (RN-003)');
        }
        
        $this->update(['status' => self::STATUS_ACCEPTED]);
        ApplicationStatusHistory::createRecord($this, $reason);
    }

    /**
     * Cambiar a estado rechazado
     */
    public function reject(?string $reason = null): void
    {
        if ($this->isFinalized()) {
            throw new \Exception('Cannot reject a finalized application (RN-003)');
        }
        
        $this->update(['status' => self::STATUS_REJECTED]);
        ApplicationStatusHistory::createRecord($this, $reason);
    }

    /**
     * Obtener candidato desde JSONPlaceholder
     * Usado para mostrar datos de candidato en respuestas
     */
    public function getCandidateData(): ?array
    {
        $candidateService = app(\App\Services\CandidateService::class);
        
        try {
            return $candidateService->getCandidateById($this->candidate_id);
        } catch (\Exception $e) {
            return null;
        }
    }
}
```

---

### Model: ApplicationStatusHistory

**Archivo:** `app/Models/ApplicationStatusHistory.php`

```php
<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Carbon\Carbon;

/**
 * @property-read int $id
 * @property int $application_id
 * @property string|null $old_status
 * @property string $new_status
 * @property Carbon $changed_at
 * @property string|null $reason
 * @property-read Application $application
 */
class ApplicationStatusHistory extends Model
{
    /**
     * Tabla asociada
     */
    protected $table = 'application_status_history';

    /**
     * Sin timestamps automáticos (changed_at es manual)
     */
    public $timestamps = false;

    /**
     * Atributos asignables
     */
    protected $fillable = [
        'application_id',
        'old_status',
        'new_status',
        'changed_at',
        'reason',
    ];

    /**
     * Casting
     */
    protected $casts = [
        'application_id' => 'integer',
        'old_status' => 'string',
        'new_status' => 'string',
        'changed_at' => 'datetime',
        'reason' => 'string',
    ];

    /**
     * Relación: Pertenece a una postulación
     */
    public function application(): BelongsTo
    {
        return $this->belongsTo(Application::class);
    }

    /**
     * Factory method: Crear registro de cambio
     * Usado después de update de status en Application
     */
    public static function createRecord(
        Application $application,
        ?string $reason = null
    ): self {
        return static::create([
            'application_id' => $application->id,
            'old_status' => $application->getOriginal('status'),
            'new_status' => $application->status,
            'changed_at' => Carbon::now(),
            'reason' => $reason,
        ]);
    }

    /**
     * Scope: Filtrar por postulación
     */
    public function scopeForApplication($query, int $applicationId)
    {
        return $query->where('application_id', $applicationId)
                    ->orderBy('changed_at', 'desc');
    }

    /**
     * Scope: Cambios recientes
     */
    public function scopeRecent($query, int $days = 7)
    {
        return $query->where('changed_at', '>=', Carbon::now()->subDays($days))
                    ->orderBy('changed_at', 'desc');
    }

    /**
     * Scope: Por tipo de cambio
     */
    public function scopeTransition($query, string $from, string $to)
    {
        return $query->where('old_status', $from)
                    ->where('new_status', $to);
    }
}
```

---

## Relaciones

Las relaciones en Eloquent permiten acceder a datos relacionados de forma intuitiva.

### One-to-Many: Job → Applications

```php
// En Job.php
public function applications(): HasMany
{
    return $this->hasMany(Application::class);
}

// Uso:
$job = Job::find(1);
$applications = $job->applications;          // Lazy load (evitar en producción)
$applications = $job->load('applications');  // Lazy load explícito
$applications = Job::with('applications')->find(1)->applications; // Eager load
```

### Many-to-One: Application → Job

```php
// En Application.php
public function job(): BelongsTo
{
    return $this->belongsTo(Job::class);
}

// Uso:
$application = Application::find(1);
$jobTitle = $application->job->title;        // Acceso a relación
$job = Application::with('job')->find(1)->job; // Eager load
```

### One-to-Many: Application → ApplicationStatusHistory

```php
// En Application.php
public function statusHistory(): HasMany
{
    return $this->hasMany(ApplicationStatusHistory::class)
                ->orderBy('changed_at', 'desc');
}

// Uso:
$history = $application->statusHistory;  // Todos los cambios ordenados
```

---

## Accessors y Mutators (Attributes API)

Laravel 12 usa la **Attributes API** para transformar datos antes de guardar/retornar.

### Ejemplo: Normalizar datos de Job

```php
namespace App\Models;

use Illuminate\Database\Eloquent\Attributes\ObservedBy;
use Illuminate\Database\Eloquent\Casts\Attribute;

class Job extends Model
{
    /**
     * Accessor: Retornar título en uppercase para API
     * Uso: $job->title_upper (no toca BD)
     */
    protected function titleUpper(): Attribute
    {
        return Attribute::make(
            get: fn (string $value) => strtoupper($this->title),
        );
    }

    /**
     * Accessor: Slug de la oferta
     * Uso: $job->slug
     */
    protected function slug(): Attribute
    {
        return Attribute::make(
            get: fn () => str($this->title)
                        ->slug()
                        ->value(),
        );
    }

    /**
     * Mutator: Limpiar espacios en título
     * Ejecutado al hacer create() o update()
     */
    protected function title(): Attribute
    {
        return Attribute::make(
            set: fn (string $value) => trim($value),
        );
    }

    /**
     * Mutator: Normalizar ubicación
     */
    protected function location(): Attribute
    {
        return Attribute::make(
            set: fn (string $value) => trim(ucfirst($value)),
        );
    }

    /**
     * Accessor: Contar postulaciones
     */
    protected function applicationCount(): Attribute
    {
        return Attribute::make(
            get: fn () => $this->applications()->count(),
        );
    }

    /**
     * Accessor: Resumen de postulaciones
     */
    protected function applicationSummary(): Attribute
    {
        return Attribute::make(
            get: function () {
                return [
                    'total' => $this->applications()->count(),
                    'pending' => $this->applications()->where('status', 'pending')->count(),
                    'accepted' => $this->applications()->where('status', 'accepted')->count(),
                    'rejected' => $this->applications()->where('status', 'rejected')->count(),
                ];
            },
        );
    }
}
```

### Ejemplo: Datos de candidato virtual

```php
namespace App\Models;

use Illuminate\Database\Eloquent\Casts\Attribute;

class Application extends Model
{
    /**
     * Accessor: Obtener datos del candidato desde JSONPlaceholder
     * Uso: $application->candidate_data
     * No se almacena en BD, se consulta en tiempo real
     */
    protected function candidateData(): Attribute
    {
        return Attribute::make(
            get: fn () => $this->getCandidateData(),
        )->shouldCache(false);
    }

    /**
     * Accessor: Nombre del candidato (desde JSONPlaceholder)
     */
    protected function candidateName(): Attribute
    {
        return Attribute::make(
            get: function () {
                $data = $this->getCandidateData();
                return $data['name'] ?? 'Unknown';
            },
        );
    }

    /**
     * Accessor: Mostrar estado en formato legible
     */
    protected function statusLabel(): Attribute
    {
        return Attribute::make(
            get: fn () => match($this->status) {
                'pending' => 'Pendiente',
                'accepted' => 'Aceptado',
                'rejected' => 'Rechazado',
                default => 'Desconocido',
            },
        );
    }
}
```

---

## Query Scopes

Los scopes son métodos reutilizables para aplicar condiciones a queries.

### Scopes en Job

```php
class Job extends Model
{
    /**
     * Scope: Oferta abierta
     * Uso: Job::open()->get()
     */
    public function scopeOpen($query)
    {
        return $query->where('status', 'open');
    }

    /**
     * Scope: Búsqueda combinada
     * Uso: Job::search('developer', 'Remote')->get()
     */
    public function scopeSearch($query, ?string $title = null, ?string $location = null)
    {
        if ($title) {
            $query->where('title', 'ilike', "%{$title}%")
                  ->orWhere('description', 'ilike', "%{$title}%");
        }
        
        if ($location) {
            $query->where('location', 'ilike', "%{$location}%");
        }
        
        return $query;
    }

    /**
     * Scope: Paginación con defaults
     * Uso: Job::paginated(15)->get()
     */
    public function scopePaginated($query, int $perPage = 10)
    {
        return $query->paginate($perPage);
    }

    /**
     * Scope: Con aplicaciones cargadas
     * Uso: Job::withApplications()->get()
     */
    public function scopeWithApplications($query)
    {
        return $query->with('applications');
    }
}
```

### Scopes en Application

```php
class Application extends Model
{
    /**
     * Scope: Aplicaciones recientes
     * Uso: Application::recent()->get()
     */
    public function scopeRecent($query, int $days = 30)
    {
        return $query->where('applied_at', '>=', Carbon::now()->subDays($days))
                    ->orderBy('applied_at', 'desc');
    }

    /**
     * Scope: Aplicaciones sin revisar
     * Uso: Application::pending()->get()
     */
    public function scopePending($query)
    {
        return $query->where('status', 'pending');
    }

    /**
     * Scope: De una oferta específica
     * Uso: Application::forJob(1)->get()
     */
    public function scopeForJob($query, int $jobId)
    {
        return $query->where('job_id', $jobId)
                    ->with('job');
    }

    /**
     * Scope: Múltiples filtros
     */
    public function scopeFilter($query, array $filters)
    {
        return $query
            ->when(isset($filters['status']), 
                   fn ($q) => $q->where('status', $filters['status']))
            ->when(isset($filters['job_id']), 
                   fn ($q) => $q->where('job_id', $filters['job_id']))
            ->when(isset($filters['candidate_id']), 
                   fn ($q) => $q->where('candidate_id', $filters['candidate_id']));
    }
}
```

---

## Casting y Type Mapping

El casting automático convierte tipos de BD a PHP tipos.

```php
class Job extends Model
{
    protected $casts = [
        // Tipos básicos
        'id' => 'integer',
        'status' => 'string',
        'title' => 'string',
        
        // Fechas
        'created_at' => 'datetime:Y-m-d H:i:s',
        'updated_at' => 'datetime:Y-m-d H:i:s',
        
        // Booleanos (si tuvieras)
        // 'is_active' => 'boolean',
        
        // JSON (si tuvieras arrays JSON)
        // 'metadata' => 'array',
        // 'settings' => 'json',
        
        // Colecciones
        // 'tags' => 'collection',
    ];
}

class Application extends Model
{
    protected $casts = [
        'candidate_id' => 'integer',
        'job_id' => 'integer',
        'status' => 'string',
        'applied_at' => 'datetime:Y-m-d H:i:s',
        'updated_at' => 'datetime:Y-m-d H:i:s',
    ];
}
```

---

## Model Observers (Auditoría)

Los Observers permiten ejecutar lógica cuando ocurren eventos en modelos.

### Observer: ApplicationObserver

**Archivo:** `app/Observers/ApplicationObserver.php`

```php
<?php

namespace App\Observers;

use App\Models\Application;
use App\Models\ApplicationStatusHistory;
use Illuminate\Support\Facades\Log;

class ApplicationObserver
{
    /**
     * Ejecutado cuando se crea una aplicación
     * Loguea la nueva postulación
     */
    public function created(Application $application): void
    {
        Log::info('Application created', [
            'application_id' => $application->id,
            'candidate_id' => $application->candidate_id,
            'job_id' => $application->job_id,
            'status' => $application->status,
        ]);

        // Crear registro inicial en historial
        ApplicationStatusHistory::create([
            'application_id' => $application->id,
            'old_status' => null,
            'new_status' => $application->status,
            'changed_at' => $application->applied_at,
            'reason' => 'Initial application',
        ]);
    }

    /**
     * Ejecutado cuando se actualiza una aplicación
     * Valida cambios y registra en historial
     */
    public function updated(Application $application): void
    {
        $statusChanged = $application->isDirty('status');
        
        if ($statusChanged) {
            $oldStatus = $application->getOriginal('status');
            
            Log::info('Application status changed', [
                'application_id' => $application->id,
                'old_status' => $oldStatus,
                'new_status' => $application->status,
            ]);

            // Crear registro en historial
            ApplicationStatusHistory::create([
                'application_id' => $application->id,
                'old_status' => $oldStatus,
                'new_status' => $application->status,
                'changed_at' => now(),
            ]);
        }
    }

    /**
     * Ejecutado cuando se elimina una aplicación
     * Loguea la eliminación
     */
    public function deleted(Application $application): void
    {
        Log::warning('Application deleted', [
            'application_id' => $application->id,
            'candidate_id' => $application->candidate_id,
            'job_id' => $application->job_id,
        ]);
    }

    /**
     * Ejecutado cuando se restaura (soft delete)
     */
    public function restored(Application $application): void
    {
        Log::info('Application restored', [
            'application_id' => $application->id,
        ]);
    }
}
```

### Registrar Observer

**Archivo:** `app/Providers/AppServiceProvider.php`

```php
<?php

namespace App\Providers;

use App\Models\Application;
use App\Observers\ApplicationObserver;
use Illuminate\Support\ServiceProvider;

class AppServiceProvider extends ServiceProvider
{
    /**
     * Register services.
     */
    public function register(): void
    {
        //
    }

    /**
     * Bootstrap services.
     */
    public function boot(): void
    {
        // Registrar observers
        Application::observe(ApplicationObserver::class);
        
        // IMPORTANTE: Habilitar strict mode en desarrollo
        // Previene lazy loading accidental de relaciones
        if (!$this->app->isProduction()) {
            Model::shouldBeStrict();
        }
    }
}
```

---

## Factories

Las factories generan datos ficticios para testing.

### Factory: JobFactory

**Archivo:** `database/factories/JobFactory.php`

```php
<?php

namespace Database\Factories;

use App\Models\Job;
use Illuminate\Database\Eloquent\Factories\Factory;

class JobFactory extends Factory
{
    /**
     * El modelo que este factory crea
     */
    protected $model = Job::class;

    /**
     * Define los valores por defecto para el modelo
     */
    public function definition(): array
    {
        return [
            'title' => $this->faker->jobTitle(),
            'description' => $this->faker->sentences(5, asText: true),
            'company' => $this->faker->company(),
            'location' => $this->faker->randomElement([
                'Remote',
                'Santiago, Chile',
                'Hybrid (Santiago)',
                'Buenos Aires, Argentina',
            ]),
            'status' => $this->faker->randomElement(['open', 'closed']),
            'created_at' => $this->faker->dateTimeBetween('-3 months'),
        ];
    }

    /**
     * State: Oferta abierta
     * Uso: JobFactory::new()->open()->create()
     */
    public function open(): self
    {
        return $this->state(fn (array $attributes) => [
            'status' => 'open',
        ]);
    }

    /**
     * State: Oferta cerrada
     */
    public function closed(): self
    {
        return $this->state(fn (array $attributes) => [
            'status' => 'closed',
        ]);
    }

    /**
     * State: Oferta remote
     */
    public function remote(): self
    {
        return $this->state(fn (array $attributes) => [
            'location' => 'Remote',
        ]);
    }

    /**
     * State: TechCorp
     */
    public function techCorp(): self
    {
        return $this->state(fn (array $attributes) => [
            'company' => 'TechCorp',
        ]);
    }
}
```

### Factory: ApplicationFactory

**Archivo:** `database/factories/ApplicationFactory.php`

```php
<?php

namespace Database\Factories;

use App\Models\Application;
use App\Models\Job;
use Illuminate\Database\Eloquent\Factories\Factory;

class ApplicationFactory extends Factory
{
    protected $model = Application::class;

    public function definition(): array
    {
        return [
            'candidate_id' => $this->faker->randomDigitNotNull(),
            'job_id' => Job::factory(),
            'status' => $this->faker->randomElement(['pending', 'accepted', 'rejected']),
            'applied_at' => $this->faker->dateTimeBetween('-1 month'),
        ];
    }

    /**
     * State: Postulación pendiente
     */
    public function pending(): self
    {
        return $this->state(fn (array $attributes) => [
            'status' => 'pending',
        ]);
    }

    /**
     * State: Postulación aceptada
     */
    public function accepted(): self
    {
        return $this->state(fn (array $attributes) => [
            'status' => 'accepted',
        ]);
    }

    /**
     * State: Con oferta específica
     */
    public function forJob(Job $job): self
    {
        return $this->state(fn (array $attributes) => [
            'job_id' => $job->id,
        ]);
    }
}
```

### Uso de Factories en Tests

```php
// Crear 1 registro
$job = Job::factory()->create();

// Crear 10 registros
$jobs = Job::factory(10)->create();

// Con states específicos
$openJob = Job::factory()->open()->create();

// Con atributos override
$job = Job::factory()->create([
    'title' => 'Custom Title',
    'company' => 'CustomCorp',
]);

// Usar factory sin guardar (para testing)
$job = Job::factory()->make();
```

---

## Seeders

Los seeders populan la BD con datos iniciales.

### DatabaseSeeder

**Archivo:** `database/seeders/DatabaseSeeder.php`

```php
<?php

namespace Database\Seeders;

use Illuminate\Database\Seeder;

class DatabaseSeeder extends Seeder
{
    /**
     * Seed the application's database.
     * Ejecutado con: php artisan db:seed
     */
    public function run(): void
    {
        // Ejecutar todos los seeders
        $this->call([
            JobBoardSeeder::class,
        ]);
    }
}
```

### JobBoardSeeder

**Archivo:** `database/seeders/JobBoardSeeder.php`

```php
<?php

namespace Database\Seeders;

use App\Models\Application;
use App\Models\ApplicationStatusHistory;
use App\Models\Job;
use Illuminate\Database\Seeder;
use Carbon\Carbon;

class JobBoardSeeder extends Seeder
{
    /**
     * Seed the job board data
     */
    public function run(): void
    {
        // Limpiar datos previos
        ApplicationStatusHistory::truncate();
        Application::truncate();
        Job::truncate();

        // Crear 5 ofertas abiertas
        $openJobs = Job::factory()
            ->open()
            ->count(5)
            ->create();

        // Crear 3 ofertas cerradas
        $closedJobs = Job::factory()
            ->closed()
            ->count(3)
            ->create();

        // Crear postulaciones para ofertas abiertas
        foreach ($openJobs as $job) {
            // 2-5 postulaciones por oferta
            Application::factory()
                ->forJob($job)
                ->count(rand(2, 5))
                ->create()
                ->each(function (Application $app) {
                    // Crear historial manualmente (ya que estamos en seeding)
                    ApplicationStatusHistory::create([
                        'application_id' => $app->id,
                        'old_status' => null,
                        'new_status' => $app->status,
                        'changed_at' => $app->applied_at,
                        'reason' => 'Initial application',
                    ]);
                });
        }

        // Crear postulaciones para ofertas cerradas
        foreach ($closedJobs as $job) {
            Application::factory()
                ->forJob($job)
                ->count(rand(1, 3))
                ->create()
                ->each(function (Application $app) {
                    ApplicationStatusHistory::create([
                        'application_id' => $app->id,
                        'old_status' => null,
                        'new_status' => $app->status,
                        'changed_at' => $app->applied_at,
                        'reason' => 'Initial application',
                    ]);
                });
        }

        // Log
        echo "\n✅ Job Board seeding completed:\n";
        echo "   - " . Job::count() . " jobs\n";
        echo "   - " . Application::count() . " applications\n";
        echo "   - " . ApplicationStatusHistory::count() . " history records\n\n";
    }
}
```

---

## Best Practices Laravel 12

### 1. Eager Loading (Evitar N+1 queries)

```php
// ❌ MAL: Lazy loading (N+1 query problem)
$jobs = Job::all();
foreach ($jobs as $job) {
    echo count($job->applications); // SELECT * FROM applications WHERE job_id = ?
}

// ✅ BIEN: Eager loading
$jobs = Job::with('applications')->get();
foreach ($jobs as $job) {
    echo count($job->applications); // Ya está en memoria
}

// ✅ BIEN: Con condiciones
$jobs = Job::with(['applications' => function ($query) {
    $query->where('status', 'pending');
}])->get();
```

### 2. Scopes para queries reutilizables

```php
// ❌ MAL: Lógica repetida
$openTechCorp = Job::where('status', 'open')
                    ->where('company', 'TechCorp')
                    ->orderBy('created_at', 'desc')
                    ->get();

// ✅ BIEN: Usar scopes
$openTechCorp = Job::open()
                    ->byCompany('TechCorp')
                    ->recent()
                    ->get();
```

### 3. Mass Assignment (Fillable)

```php
// ✅ BIEN: Definir fillable explícitamente
class Job extends Model
{
    protected $fillable = ['title', 'description', 'company', 'location', 'status'];
}

// Ahora es seguro:
$job = Job::create($request->validated());
```

### 4. Strict Mode en Desarrollo

```php
// En AppServiceProvider.php
public function boot(): void
{
    if (!$this->app->isProduction()) {
        Model::shouldBeStrict();
    }
}

// Esto previene:
// - Lazy loading accidental
// - Atributos faltantes
// - Relaciones indefinidas
```

### 5. Transacciones para cambios críticos

```php
use Illuminate\Support\Facades\DB;

DB::transaction(function () {
    $application = Application::findOrFail($id);
    
    // RN-003: Validar que no sea final
    if ($application->isFinalized()) {
        throw new \Exception('Cannot change finalized application');
    }
    
    $application->update(['status' => 'accepted']);
    ApplicationStatusHistory::createRecord($application);
});
```

### 6. Documentación PHPDoc

```php
/**
 * @property-read int $id
 * @property string $title
 * @property string $description
 * @property string $company
 * @property string $location
 * @property string $status (open|closed)
 * @property Carbon $created_at
 * @property Carbon $updated_at
 * @property-read \Illuminate\Database\Eloquent\Collection|Application[] $applications
 */
class Job extends Model
{
    // ...
}
```

---

## Comandos Artisan

### Crear/Ejecutar Migraciones

```bash
# Crear nueva migration
php artisan make:migration create_jobs_table

# Ejecutar todas las migrations
php artisan migrate

# Revertir últimas migrations
php artisan migrate:rollback

# Reset completo (⚠️ elimina datos)
php artisan migrate:reset

# Refresh (reset + migrate + seed)
php artisan migrate:refresh --seed

# Ver estado de migrations
php artisan migrate:status
```

### Crear Models con todo incluido

```bash
# Modelo con migration, factory, seeder, controller
php artisan make:model Job -mfsc

# Modelo con todo (máximo)
php artisan make:model Job --all
```

### Inspeccionar Models

```bash
# Ver información del modelo
php artisan model:show Job

# Ver relaciones
php artisan model:show Job --relations
```

### Seeders

```bash
# Ejecutar seeder específico
php artisan db:seed --class=JobBoardSeeder

# Ejecutar todos los seeders
php artisan db:seed

# Con refresh
php artisan migrate:refresh --seed
```

### Database

```bash
# Crear backup
pg_dump -U job_user job_board > backup.sql

# Restaurar desde backup
psql -U job_user job_board < backup.sql

# Ver queries lentas en desarrollo
php artisan db:slowquery
```

---

## Checklist de Implementación

- [ ] Crear migrations (jobs, applications, application_status_history)
- [ ] Crear modelos Job, Application, ApplicationStatusHistory
- [ ] Definir relaciones (HasMany, BelongsTo)
- [ ] Agregar scopes útiles
- [ ] Implementar Attributes API (accessors/mutators)
- [ ] Crear JobFactory y ApplicationFactory
- [ ] Crear JobBoardSeeder
- [ ] Registrar ApplicationObserver
- [ ] Habilitar Strict Mode en AppServiceProvider
- [ ] Agregar PHPDoc a todos los modelos
- [ ] Ejecutar migrations: `php artisan migrate`
- [ ] Seed de datos: `php artisan db:seed`
- [ ] Tests: `php artisan test`
- [ ] Verificar queries lentas con `php artisan tinker`

---

## Resumen de Mapeo BD → Eloquent

| Tabla | Modelo | Relación | Scopes |
|-------|--------|----------|--------|
| `jobs` | `Job` | `hasMany(Application)` | `open()`, `search()`, `byCompany()` |
| `applications` | `Application` | `belongsTo(Job)`, `hasMany(StatusHistory)` | `pending()`, `forJob()`, `recent()` |
| `application_status_history` | `ApplicationStatusHistory` | `belongsTo(Application)` | `forApplication()`, `recent()` |

---

**Documento de Persistencia creado por Arquitecto Senior — Laravel 12 Best Practices 2025-2026** 🚀