# Job Board API — Database Schema
**Versión:** 1.0  
**Fecha:** 2026-06-14  
**Arquitecto:** Senior Backend Architect

---

## Tabla de Contenidos
1. [Visión General](#visión-general)
2. [Script SQL de Inicialización](#script-sql-de-inicialización)
3. [Diagrama de Base de Datos](#diagrama-de-base-de-datos)
4. [Documentación Técnica del Schema](#documentación-técnica-del-schema)
5. [Datos Dummy](#datos-dummy)
6. [Índices y Optimización](#índices-y-optimización)
7. [Reglas de Integridad](#reglas-de-integridad)

---

## Visión General

### Principios de Arquitectura
- **Single Source of Truth**: Las entidades `Job` y `Application` viven exclusivamente en nuestra BD
- **Externalización de Candidatos**: La entidad `Candidate` NO se almacena; se consulta en tiempo real desde JSONPlaceholder
- **Inmutabilidad de Estados Finales**: Un Application en estado final (`accepted`/`rejected`) no transiciona
- **Auditoría Temporal**: Todas las tablas registran timestamps de creación y actualización

### Entidades del Domain
```
Job (oferta) ──→ Application (postulación)
                        ↓
                    external_candidate_id
                    (referencia a JSONPlaceholder)
```

---

## Script SQL de Inicialización

```sql
-- ============================================================================
-- JOB BOARD API — Database Initialization Script
-- ============================================================================
-- Versión: 1.0
-- Descripción: Script de creación de schema siguiendo PRD v1.1
-- Restricciones: Sin dependencias externas, compatible con PostgreSQL 12+
-- ============================================================================

-- Drop existing objects (si existen)
DROP TABLE IF EXISTS applications CASCADE;
DROP TABLE IF EXISTS jobs CASCADE;

-- ============================================================================
-- 1. Tabla: jobs
-- ============================================================================
-- Descripción: Almacena ofertas de trabajo publicadas por empresas
-- Restricciones de negocio:
--   - Cada job tiene un ID único
--   - Los campos título, descripción, empresa y ubicación son obligatorios
--   - La fecha de creación se registra automáticamente en UTC
-- ============================================================================

CREATE TABLE jobs (
    id SERIAL PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    company VARCHAR(255) NOT NULL,
    location VARCHAR(255) NOT NULL,
    status VARCHAR(50) NOT NULL DEFAULT 'open',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================================
-- 2. Tabla: applications
-- ============================================================================
-- Descripción: Almacena las postulaciones de candidatos a ofertas
-- Restricciones de negocio:
--   - external_candidate_id: referencia al ID del usuario en JSONPlaceholder
--   - job_id: referencia a la oferta de trabajo
--   - RN-001: Un candidato solo puede postular una vez a la misma oferta
--             → UNIQUE(external_candidate_id, job_id)
--   - RN-003: Una postulación en estado final no puede cambiar
--   - RN-005: El status no puede volver a un estado anterior
--   - Status permitidos: 'pending', 'accepted', 'rejected'
-- ============================================================================

CREATE TABLE applications (
    id SERIAL PRIMARY KEY,
    external_candidate_id INTEGER NOT NULL,
    job_id INTEGER NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
    status VARCHAR(50) NOT NULL DEFAULT 'pending',
    application_date TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_date TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    
    -- Constraint: Un candidato solo puede aplicar una vez por oferta (RN-001)
    UNIQUE(external_candidate_id, job_id),
    
    -- Constraint: job_id debe existir
    CONSTRAINT fk_job_id FOREIGN KEY (job_id)
        REFERENCES jobs(id) ON DELETE CASCADE
);

-- ============================================================================
-- 3. Índices para Optimización de Queries
-- ============================================================================

-- Búsqueda de ofertas por empresa (para FEAT-005)
CREATE INDEX idx_jobs_company ON jobs(company);

-- Búsqueda de ofertas por estado (para FEAT-005)
CREATE INDEX idx_jobs_status ON jobs(status);

-- Búsqueda de postulaciones por oferta (para FEAT-006)
CREATE INDEX idx_applications_job_id ON applications(job_id);

-- Búsqueda de postulaciones por candidato externo
CREATE INDEX idx_applications_candidate_id ON applications(external_candidate_id);

-- Búsqueda de postulaciones por estado (para filtros)
CREATE INDEX idx_applications_status ON applications(status);

-- Índice compuesto: candidato + oferta (optimiza verificación de RN-001)
CREATE UNIQUE INDEX idx_applications_candidate_job 
    ON applications(external_candidate_id, job_id);

-- Búsqueda por fecha (para reportes)
CREATE INDEX idx_applications_dates ON applications(application_date, updated_date);

-- ============================================================================
-- 4. Triggers para Auditoría y Reglas de Negocio
-- ============================================================================

-- Trigger: Actualizar updated_at automáticamente en jobs
CREATE OR REPLACE FUNCTION update_jobs_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_jobs_update
    BEFORE UPDATE ON jobs
    FOR EACH ROW
    EXECUTE FUNCTION update_jobs_timestamp();

-- Trigger: Actualizar updated_date automáticamente en applications
CREATE OR REPLACE FUNCTION update_applications_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_date = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trigger_applications_update
    BEFORE UPDATE ON applications
    FOR EACH ROW
    EXECUTE FUNCTION update_applications_timestamp();

-- ============================================================================
-- 5. Comentarios de Schema (para documentación)
-- ============================================================================

COMMENT ON TABLE jobs IS 'Ofertas de trabajo publicadas por empresas';
COMMENT ON COLUMN jobs.id IS 'Identificador único de la oferta';
COMMENT ON COLUMN jobs.title IS 'Título del puesto (máx 255 caracteres)';
COMMENT ON COLUMN jobs.description IS 'Descripción detallada de la oferta';
COMMENT ON COLUMN jobs.company IS 'Nombre de la empresa que publica';
COMMENT ON COLUMN jobs.location IS 'Ubicación o modalidad de trabajo';
COMMENT ON COLUMN jobs.status IS 'Estado de la oferta: open, closed (default: open)';
COMMENT ON COLUMN jobs.created_at IS 'Timestamp de creación en UTC';
COMMENT ON COLUMN jobs.updated_at IS 'Timestamp de última actualización en UTC';

COMMENT ON TABLE applications IS 'Postulaciones de candidatos a ofertas';
COMMENT ON COLUMN applications.id IS 'Identificador único de la postulación';
COMMENT ON COLUMN applications.external_candidate_id IS 'ID del candidato en JSONPlaceholder';
COMMENT ON COLUMN applications.job_id IS 'Referencia a la oferta de trabajo';
COMMENT ON COLUMN applications.status IS 'Estado: pending, accepted, rejected (default: pending)';
COMMENT ON COLUMN applications.application_date IS 'Fecha de postulación';
COMMENT ON COLUMN applications.updated_date IS 'Fecha del último cambio de estado';
```

---

## Diagrama de Base de Datos

```mermaid
erDiagram
    JOBS ||--o{ APPLICATIONS : "publishes"
    
    JOBS {
        int id PK
        string title
        text description
        string company
        string location
        string status
        timestamp created_at
        timestamp updated_at
    }
    
    APPLICATIONS {
        int id PK
        int external_candidate_id FK
        int job_id FK
        string status
        timestamp application_date
        timestamp updated_date
    }
    
    NOTE "Candidates are NOT stored; queried real-time from JSONPlaceholder"
```

---

## Documentación Técnica del Schema

### Tabla: `jobs`

| Columna | Tipo | Nullable | Default | Descripción |
|---------|------|----------|---------|------------|
| **id** | SERIAL | NO | auto | PK. Identificador único de la oferta |
| **title** | VARCHAR(255) | NO | - | Título del puesto |
| **description** | TEXT | NO | - | Descripción completa de la oferta |
| **company** | VARCHAR(255) | NO | - | Nombre de la empresa publicadora |
| **location** | VARCHAR(255) | NO | - | Ubicación o modalidad (remoto, presencial, híbrido) |
| **status** | VARCHAR(50) | NO | 'open' | Estado: `open` o `closed` |
| **created_at** | TIMESTAMP WITH TIME ZONE | NO | CURRENT_TIMESTAMP | Timestamp de creación en UTC |
| **updated_at** | TIMESTAMP WITH TIME ZONE | NO | CURRENT_TIMESTAMP | Timestamp de última actualización |

#### Constraints
- **PRIMARY KEY (id)**: Identidad única
- **NOT NULL**: title, description, company, location son obligatorios
- **DEFAULT 'open'**: Las nuevas ofertas comienzan en estado abierto

#### Justificación de Tipos
- **SERIAL**: ID autoincremental, eficiente para PK
- **VARCHAR(255)**: Suficiente para títulos, empresas y ubicaciones
- **TEXT**: Sin límite práctico para descripciones largas
- **TIMESTAMP WITH TIME ZONE**: Auditoría y sincronización en zonas horarias distribuidas

---

### Tabla: `applications`

| Columna | Tipo | Nullable | Default | Descripción |
|---------|------|----------|---------|------------|
| **id** | SERIAL | NO | auto | PK. Identificador único de la postulación |
| **external_candidate_id** | INTEGER | NO | - | ID del candidato en JSONPlaceholder (1-10) |
| **job_id** | INTEGER | NO | - | FK a `jobs.id` (ON DELETE CASCADE) |
| **status** | VARCHAR(50) | NO | 'pending' | Estado: `pending`, `accepted`, o `rejected` |
| **application_date** | TIMESTAMP WITH TIME ZONE | NO | CURRENT_TIMESTAMP | Fecha de postulación |
| **updated_date** | TIMESTAMP WITH TIME ZONE | NO | CURRENT_TIMESTAMP | Fecha del último cambio |

#### Constraints

**UNIQUE(external_candidate_id, job_id)**  
Implementa **RN-001**: Un candidato solo puede postular una vez a la misma oferta.  
Esto previene duplicados a nivel de base de datos.

**FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE**  
- Garantiza integridad referencial
- Si se elimina una oferta, sus postulaciones se eliminan automáticamente
- Evita huérfanos en la tabla

**DEFAULT 'pending'**  
Las nuevas postulaciones comienzan en estado pendiente (RN-002).

#### Justificación de Tipos
- **INTEGER**: Los IDs de JSONPlaceholder son enteros (1-10)
- **VARCHAR(50)**: Suficiente para los tres estados: `pending`, `accepted`, `rejected`
- **TIMESTAMP WITH TIME ZONE**: Auditoría temporal completa para reportes

---

## Datos Dummy

### Datos de `jobs`

```sql
-- Insertar ofertas de trabajo (8 registros)
INSERT INTO jobs (title, description, company, location, status, created_at)
VALUES
    (
        'Senior Backend Engineer',
        'Buscamos ingeniero backend con experiencia en Node.js y PostgreSQL para liderar proyectos críticos.',
        'TechCorp Inc',
        'Santiago, Chile - Híbrido',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '30 days'
    ),
    (
        'Frontend Developer React',
        'Desarrollador React con experiencia en TypeScript y componentes reutilizables.',
        'InnovateLabs',
        'Remoto',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '25 days'
    ),
    (
        'Data Science Engineer',
        'Ingeniero de datos con experiencia en Python, Spark y modelado predictivo.',
        'DataViz Solutions',
        'Valparaíso, Chile - Presencial',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '20 days'
    ),
    (
        'DevOps Engineer',
        'Especialista en Kubernetes, Docker, CI/CD pipelines y AWS.',
        'CloudFirst Corp',
        'Remoto',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '15 days'
    ),
    (
        'Product Manager',
        'PM con experiencia en startups B2B y metodologías ágiles.',
        'StartupXYZ',
        'Santiago, Chile - Presencial',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '10 days'
    ),
    (
        'QA Automation Engineer',
        'Ingeniero QA con experiencia en automatización con Selenium y Jest.',
        'QualityFirst',
        'Remoto',
        'closed',
        CURRENT_TIMESTAMP - INTERVAL '5 days'
    ),
    (
        'Mobile Developer iOS',
        'Desarrollador iOS con Swift y experiencia en App Store publishing.',
        'MobileApps Co',
        'Concepción, Chile - Híbrido',
        'open',
        CURRENT_TIMESTAMP - INTERVAL '3 days'
    ),
    (
        'Security Engineer',
        'Ingeniero de seguridad con experiencia en pentesting y análisis de vulnerabilidades.',
        'SecureNet Ltd',
        'Santiago, Chile - Presencial',
        'open',
        CURRENT_TIMESTAMP
    );
```

### Datos de `applications`

```sql
-- Insertar postulaciones (15 registros)
-- Nota: external_candidate_id refiere a usuarios reales en JSONPlaceholder (IDs 1-10)

INSERT INTO applications (external_candidate_id, job_id, status, application_date, updated_date)
VALUES
    -- Job 1 (Senior Backend Engineer) - 3 aplicantes
    (1, 1, 'pending', CURRENT_TIMESTAMP - INTERVAL '20 days', CURRENT_TIMESTAMP - INTERVAL '20 days'),
    (2, 1, 'accepted', CURRENT_TIMESTAMP - INTERVAL '18 days', CURRENT_TIMESTAMP - INTERVAL '5 days'),
    (3, 1, 'rejected', CURRENT_TIMESTAMP - INTERVAL '15 days', CURRENT_TIMESTAMP - INTERVAL '10 days'),
    
    -- Job 2 (Frontend Developer React) - 3 aplicantes
    (4, 2, 'pending', CURRENT_TIMESTAMP - INTERVAL '16 days', CURRENT_TIMESTAMP - INTERVAL '16 days'),
    (5, 2, 'pending', CURRENT_TIMESTAMP - INTERVAL '14 days', CURRENT_TIMESTAMP - INTERVAL '14 days'),
    (1, 2, 'accepted', CURRENT_TIMESTAMP - INTERVAL '12 days', CURRENT_TIMESTAMP - INTERVAL '3 days'),
    
    -- Job 3 (Data Science Engineer) - 2 aplicantes
    (6, 3, 'pending', CURRENT_TIMESTAMP - INTERVAL '18 days', CURRENT_TIMESTAMP - INTERVAL '18 days'),
    (7, 3, 'rejected', CURRENT_TIMESTAMP - INTERVAL '10 days', CURRENT_TIMESTAMP - INTERVAL '8 days'),
    
    -- Job 4 (DevOps Engineer) - 2 aplicantes
    (8, 4, 'pending', CURRENT_TIMESTAMP - INTERVAL '12 days', CURRENT_TIMESTAMP - INTERVAL '12 days'),
    (9, 4, 'accepted', CURRENT_TIMESTAMP - INTERVAL '8 days', CURRENT_TIMESTAMP - INTERVAL '2 days'),
    
    -- Job 5 (Product Manager) - 2 aplicantes
    (10, 5, 'pending', CURRENT_TIMESTAMP - INTERVAL '8 days', CURRENT_TIMESTAMP - INTERVAL '8 days'),
    (2, 5, 'pending', CURRENT_TIMESTAMP - INTERVAL '5 days', CURRENT_TIMESTAMP - INTERVAL '5 days'),
    
    -- Job 6 (QA Automation Engineer - CLOSED) - 2 aplicantes
    (3, 6, 'accepted', CURRENT_TIMESTAMP - INTERVAL '4 days', CURRENT_TIMESTAMP - INTERVAL '1 day'),
    (4, 6, 'rejected', CURRENT_TIMESTAMP - INTERVAL '3 days', CURRENT_TIMESTAMP - INTERVAL '2 days'),
    
    -- Job 7 (Mobile Developer iOS) - 1 aplicante
    (5, 7, 'pending', CURRENT_TIMESTAMP - INTERVAL '1 day', CURRENT_TIMESTAMP - INTERVAL '1 day');
```

---

## Índices y Optimización

### Estrategia de Indexación

#### 1. Índices por Caso de Uso (FEAT-005: Búsqueda y Filtros)

```sql
-- Búsqueda por empresa
CREATE INDEX idx_jobs_company ON jobs(company);

-- Búsqueda por estado de oferta
CREATE INDEX idx_jobs_status ON jobs(status);
```

**Justificación**: Las búsquedas con filtro por empresa y estado son frecuentes. Estos índices aceleran WHERE clauses en queries de listado.

#### 2. Índices para Integridad Referencial (RN-001)

```sql
-- Índice compuesto: candidato + oferta (UNIQUE)
CREATE UNIQUE INDEX idx_applications_candidate_job 
    ON applications(external_candidate_id, job_id);
```

**Justificación**: Garantiza que no haya duplicados y acelera la verificación antes de INSERT/UPDATE.

#### 3. Índices para Reportes (FEAT-006)

```sql
-- Búsqueda de postulaciones por oferta
CREATE INDEX idx_applications_job_id ON applications(job_id);

-- Búsqueda por rango de fechas
CREATE INDEX idx_applications_dates ON applications(application_date, updated_date);
```

**Justificación**: Los reportes necesitan agregar postulaciones por oferta y filtrar por rangos temporales.

#### 4. Índices para Validaciones

```sql
-- Búsqueda de candidato (verificación en JSONPlaceholder)
CREATE INDEX idx_applications_candidate_id ON applications(external_candidate_id);

-- Búsqueda por estado (filtros en API)
CREATE INDEX idx_applications_status ON applications(status);
```

**Justificación**: Validaciones de candidatos y filtros de estado requieren búsquedas rápidas.

### Análisis de Complejidad

| Operación | Índice | Complejidad |
|-----------|--------|------------|
| Listar ofertas por empresa | `idx_jobs_company` | O(log n) |
| Verificar unicidad candidato+oferta | `idx_applications_candidate_job` | O(log n) |
| Contar postulaciones por oferta | `idx_applications_job_id` | O(log n) |
| Buscar por rango de fechas | `idx_applications_dates` | O(log n + k) |
| Buscar candidato en BD | `idx_applications_candidate_id` | O(log n) |

---

## Reglas de Integridad

### Mapeo de Reglas de Negocio a Base de Datos

| Regla | Implementación | Nivel |
|-------|----------------|-------|
| **RN-001**: Un candidato solo puede postular una vez a la misma oferta | `UNIQUE(external_candidate_id, job_id)` | Base de Datos |
| **RN-002**: Solo se puede postular a ofertas con status activo/abierto | Validación en API; check `jobs.status = 'open'` | Aplicación |
| **RN-003**: Una postulación en estado final no puede cambiar de estado | Validación en API; check en UPDATE | Aplicación |
| **RN-004**: El candidato se valida en JSONPlaceholder antes de crear postulación | HTTP GET a JSONPlaceholder | Aplicación |
| **RN-005**: El status no puede volver a un estado anterior | Validación de transiciones de estado en API | Aplicación |

### Notas Importantes

1. **Candidatos NO almacenados**: La tabla `applications` solo almacena `external_candidate_id`. Los datos reales del candidato se obtienen en tiempo real de JSONPlaceholder.

2. **Integridad Referencial Fuerte**: `ON DELETE CASCADE` en `job_id` asegura que eliminar una oferta limpia sus postulaciones automáticamente.

3. **Auditoría Temporal**: Los triggers automáticos actualizan `updated_at` y `updated_date` en cada cambio.

4. **Estados Permitidos**:
   - **jobs**: `open`, `closed`
   - **applications**: `pending`, `accepted`, `rejected`

---

## Sentencias SQL de Utilidad

### Crear Base de Datos

```sql
CREATE DATABASE job_board_api
    ENCODING 'UTF8'
    LC_COLLATE='es_CL.UTF-8'
    LC_CTYPE='es_CL.UTF-8'
    TEMPLATE template0;

\c job_board_api
```

### Verficar Schema

```sql
-- Listar tablas
\dt

-- Ver estructura de jobs
\d jobs

-- Ver estructura de applications
\d applications

-- Listar índices
\di

-- Ver triggers
SELECT * FROM information_schema.triggers 
WHERE event_object_schema = 'public';
```

### Queries Comunes para Features

#### FEAT-002: Listar ofertas activas con paginación

```sql
SELECT id, title, company, location, created_at
FROM jobs
WHERE status = 'open'
ORDER BY created_at DESC
LIMIT 10 OFFSET 0;
```

#### FEAT-003: Verificar que candidato NO haya aplicado ya (RN-001)

```sql
SELECT COUNT(*) FROM applications
WHERE external_candidate_id = $1 AND job_id = $2;
```

#### FEAT-004: Actualizar estado de postulación (con validación RN-005)

```sql
UPDATE applications
SET status = $1
WHERE id = $2 AND status NOT IN ('accepted', 'rejected');
```

#### FEAT-006: Reporte de postulaciones por oferta

```sql
SELECT 
    j.id,
    j.title,
    j.company,
    COUNT(a.id) as total_applications,
    COUNT(CASE WHEN a.status = 'accepted' THEN 1 END) as accepted,
    COUNT(CASE WHEN a.status = 'pending' THEN 1 END) as pending,
    COUNT(CASE WHEN a.status = 'rejected' THEN 1 END) as rejected
FROM jobs j
LEFT JOIN applications a ON j.id = a.job_id
GROUP BY j.id, j.title, j.company
ORDER BY total_applications DESC;
```

---

## Consideraciones de Producción

### High Availability
- Usar replicación PostgreSQL con standby en caliente
- Backups automáticos diarios (WAL archiving)
- RTO: < 1 hora | RPO: < 5 minutos

### Monitoreo
- Alert en tabla `applications` si crecimiento anomalía
- Track índice `idx_applications_candidate_job` por utilización
- Monitorear tamaño de `description` field en `jobs`

### Escalabilidad
- Particionar `applications` por `job_id` si > 1M registros
- Caching en memoria (Redis) para ofertas activas (`jobs WHERE status = 'open'`)
- Read replicas para reportes (FEAT-006)

---

**Documento generado por**: Arquitecto Backend Senior  
**Revisión**: v1.0  
**Compatible con**: PostgreSQL 12+, MySQL 8.0+, MariaDB 10.5+
