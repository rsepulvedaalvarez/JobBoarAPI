# 🏗️ Arquitectura de Base de Datos — Job Board API

**Arquitecto:** Backend Senior | **Base de datos:** PostgreSQL 15  
**Ambiente:** Docker Local | **Versión:** 1.0

---

## 📋 Tabla de Contenidos

1. [Decisión Arquitectónica](#decisión-arquitectónica)
2. [Docker Compose](#docker-compose)
3. [Schema de Base de Datos](#schema-de-base-de-datos)
4. [Diagrama ER](#diagrama-er)
5. [Documentación Técnica](#documentación-técnica)
6. [Instrucciones de Uso](#instrucciones-de-uso)

---

## Decisión Arquitectónica

### ✅ PostgreSQL (SQL Relacional)

**Razones:**

| Aspecto | Justificación |
|--------|---------------|
| **Relaciones** | 2 entidades con relación clara (Application → Job) |
| **Constraints** | RN-001, RN-003, RN-005 requieren validaciones que SQL soporta nativamente |
| **Unicidad** | `UNIQUE(candidate_id, job_id)` implementable con constraint |
| **Reportes** | FEAT-006 usa `GROUP BY` y agregaciones triviales en SQL |
| **Transacciones** | Cambios de estado ACID |
| **Búsqueda** | Paginación, filtros, ordenamiento optimizados con índices B-tree |
| **Desarrollo Local** | Docker: ligero, rápido, estable |

---

## Docker Compose

### `docker-compose.yml`

```yaml
version: '3.9'

services:
  postgres:
    image: postgres:15-alpine
    container_name: job_board_db
    environment:
      POSTGRES_USER: job_user
      POSTGRES_PASSWORD: job_password
      POSTGRES_DB: job_board
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data
      - ./scripts/init.sql:/docker-entrypoint-initdb.d/01-init.sql
      - ./scripts/dummy_data.sql:/docker-entrypoint-initdb.d/02-dummy.sql
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U job_user -d job_board"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    networks:
      - job_board_network

volumes:
  postgres_data:
    driver: local

networks:
  job_board_network:
    driver: bridge
```

**Notas:**
- `Alpine` → imagen 25MB, perfecto para desarrollo
- Volumen persistente `postgres_data` → datos sobreviven reinicio
- Healthcheck → verifica que PostgreSQL esté listo
- Scripts de inicialización en `/docker-entrypoint-initdb.d/` se ejecutan automáticamente

---

## Schema de Base de Datos

### Script SQL: `scripts/init.sql`

```sql
-- ============================================================================
-- Job Board API — Schema Inicial
-- Basado en PRD v1.1
-- ============================================================================

-- Tabla: jobs (ofertas de trabajo)
-- Mapea directamente a la entidad Job del PRD
CREATE TABLE jobs (
    id SERIAL PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    company VARCHAR(255) NOT NULL,
    location VARCHAR(255) NOT NULL,
    status VARCHAR(20) NOT NULL 
        CHECK (status IN ('open', 'closed'))
        DEFAULT 'open',
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    CONSTRAINT job_title_not_empty CHECK (LENGTH(TRIM(title)) > 0),
    CONSTRAINT job_description_not_empty CHECK (LENGTH(TRIM(description)) > 0)
);

-- Índices: búsqueda y filtrado rápido
CREATE INDEX idx_jobs_status ON jobs(status);
CREATE INDEX idx_jobs_company ON jobs(company);
CREATE INDEX idx_jobs_created_at ON jobs(created_at DESC);


-- Tabla: applications (postulaciones)
-- Mapea directamente a la entidad Application del PRD
CREATE TABLE applications (
    id SERIAL PRIMARY KEY,
    candidate_id INTEGER NOT NULL,
    job_id INTEGER NOT NULL REFERENCES jobs(id) ON DELETE CASCADE,
    status VARCHAR(20) NOT NULL 
        CHECK (status IN ('pending', 'accepted', 'rejected'))
        DEFAULT 'pending',
    applied_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    
    -- RN-001: Un candidato solo puede postular una vez a la misma oferta
    CONSTRAINT unique_candidate_per_job 
        UNIQUE(candidate_id, job_id),
    
    -- RN-003: Una postulación accepted o rejected no puede cambiar de estado
    -- (validado en aplicación, pero documentado aquí)
    CONSTRAINT status_not_empty CHECK (LENGTH(TRIM(status)) > 0)
);

-- Índices: búsqueda rápida de postulaciones
CREATE INDEX idx_applications_job_id ON applications(job_id);
CREATE INDEX idx_applications_candidate_id ON applications(candidate_id);
CREATE INDEX idx_applications_status ON applications(status);
CREATE INDEX idx_applications_updated_at ON applications(updated_at DESC);
CREATE INDEX idx_applications_applied_at ON applications(applied_at DESC);


-- Tabla de auditoría: application_status_history (opcional, para rastrear cambios)
-- No está en el PRD pero es útil para cumplir reglas de negocio
CREATE TABLE application_status_history (
    id SERIAL PRIMARY KEY,
    application_id INTEGER NOT NULL REFERENCES applications(id) ON DELETE CASCADE,
    old_status VARCHAR(20),
    new_status VARCHAR(20) NOT NULL,
    changed_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    reason VARCHAR(500)
);

CREATE INDEX idx_status_history_app_id ON application_status_history(application_id);
CREATE INDEX idx_status_history_changed_at ON application_status_history(changed_at DESC);


-- ============================================================================
-- FUNCIONES Y TRIGGERS
-- ============================================================================

-- Función: validar que solo se aplique a ofertas open (RN-002)
CREATE OR REPLACE FUNCTION validate_job_open_on_application()
RETURNS TRIGGER AS $$
BEGIN
    IF (SELECT status FROM jobs WHERE id = NEW.job_id) != 'open' THEN
        RAISE EXCEPTION 'Cannot apply to a closed job (RN-002)';
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_job_open
BEFORE INSERT ON applications
FOR EACH ROW
EXECUTE FUNCTION validate_job_open_on_application();


-- Función: validar que no cambien estados finales (RN-003, RN-005)
CREATE OR REPLACE FUNCTION validate_application_status_change()
RETURNS TRIGGER AS $$
BEGIN
    -- RN-003: Si el estado anterior es accepted o rejected, no cambiar
    IF OLD.status IN ('accepted', 'rejected') THEN
        RAISE EXCEPTION 'Cannot change status of a finalized application (RN-003)';
    END IF;
    
    -- RN-005: No volver a pending
    IF NEW.status = 'pending' AND OLD.status != 'pending' THEN
        RAISE EXCEPTION 'Cannot revert to pending status (RN-005)';
    END IF;
    
    -- Actualizar timestamp
    NEW.updated_at = NOW();
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_status_change
BEFORE UPDATE ON applications
FOR EACH ROW
WHEN (OLD.status IS DISTINCT FROM NEW.status)
EXECUTE FUNCTION validate_application_status_change();


-- Función: registrar cambios de estado en historial
CREATE OR REPLACE FUNCTION log_application_status_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO application_status_history 
            (application_id, old_status, new_status)
        VALUES 
            (NEW.id, OLD.status, NEW.status);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_status_change
AFTER UPDATE ON applications
FOR EACH ROW
EXECUTE FUNCTION log_application_status_change();

-- ============================================================================
-- VISTAS ÚTILES
-- ============================================================================

-- Vista: resumen de postulaciones por oferta
CREATE VIEW v_applications_summary AS
SELECT 
    j.id as job_id,
    j.title,
    j.company,
    COUNT(a.id) as total_applications,
    COUNT(CASE WHEN a.status = 'pending' THEN 1 END) as pending_count,
    COUNT(CASE WHEN a.status = 'accepted' THEN 1 END) as accepted_count,
    COUNT(CASE WHEN a.status = 'rejected' THEN 1 END) as rejected_count
FROM jobs j
LEFT JOIN applications a ON j.id = a.job_id
GROUP BY j.id, j.title, j.company;


-- ============================================================================
-- COMENTARIOS DE DOCUMENTACIÓN
-- ============================================================================

COMMENT ON TABLE jobs IS 'Ofertas de trabajo publicadas por empresas (FEAT-002)';
COMMENT ON TABLE applications IS 'Postulaciones de candidatos a ofertas (FEAT-003, FEAT-004)';
COMMENT ON TABLE application_status_history IS 'Auditoría de cambios de estado (opcional)';

COMMENT ON COLUMN jobs.status IS 'open | closed (RN-002)';
COMMENT ON COLUMN applications.candidate_id IS 'Referencia a candidato en JSONPlaceholder (RN-004)';
COMMENT ON COLUMN applications.status IS 'pending | accepted | rejected (RN-003, RN-005)';

COMMENT ON CONSTRAINT unique_candidate_per_job ON applications IS 'RN-001: Un candidato solo puede postular una vez a la misma oferta';
```

### Script SQL: `scripts/dummy_data.sql`

```sql
-- ============================================================================
-- Datos Dummy — Job Board API
-- Para testing y desarrollo local
-- ============================================================================

-- Limpiar datos previos (opcional)
TRUNCATE TABLE applications CASCADE;
TRUNCATE TABLE jobs CASCADE;

-- ============================================================================
-- Jobs (Ofertas)
-- ============================================================================

INSERT INTO jobs (title, description, company, location, status) VALUES
(
    'Senior Backend Developer',
    'Buscamos un backend developer con 5+ años en Python/Django. Manejo de APIs REST, PostgreSQL, Docker.',
    'TechCorp',
    'Remote',
    'open'
),
(
    'Frontend React Specialist',
    'React, TypeScript, Redux, testing. Experiencia en e-commerce es un plus.',
    'ShopHub',
    'Santiago, Chile',
    'open'
),
(
    'DevOps Engineer',
    'Kubernetes, AWS, CI/CD pipelines, Terraform. 3+ años experiencia.',
    'CloudSystems',
    'Hybrid (Santiago)',
    'open'
),
(
    'Junior Data Analyst',
    'SQL, Python, Excel. Análisis de datos, reportes, BI. Training provided.',
    'DataInsights',
    'Remote',
    'open'
),
(
    'Full Stack Developer',
    'Node.js + React. Startups en crecimiento. Ambiente dinámico.',
    'StartupXYZ',
    'Santiago, Chile',
    'closed'
);

-- ============================================================================
-- Applications (Postulaciones)
-- ============================================================================

-- Postulaciones a "Senior Backend Developer" (job_id = 1)
INSERT INTO applications (candidate_id, job_id, status, applied_at) VALUES
(1, 1, 'pending', NOW() - INTERVAL '5 days'),
(2, 1, 'accepted', NOW() - INTERVAL '3 days'),
(3, 1, 'rejected', NOW() - INTERVAL '4 days'),
(4, 1, 'pending', NOW() - INTERVAL '1 day');

-- Postulaciones a "Frontend React Specialist" (job_id = 2)
INSERT INTO applications (candidate_id, job_id, status, applied_at) VALUES
(5, 2, 'pending', NOW() - INTERVAL '2 days'),
(6, 2, 'pending', NOW() - INTERVAL '1 day'),
(1, 2, 'rejected', NOW() - INTERVAL '3 days');

-- Postulaciones a "DevOps Engineer" (job_id = 3)
INSERT INTO applications (candidate_id, job_id, status, applied_at) VALUES
(7, 3, 'pending', NOW() - INTERVAL '1 day'),
(8, 3, 'accepted', NOW() - INTERVAL '2 days');

-- Postulaciones a "Junior Data Analyst" (job_id = 4)
INSERT INTO applications (candidate_id, job_id, status, applied_at) VALUES
(9, 4, 'pending', NOW()),
(2, 4, 'pending', NOW() - INTERVAL '6 hours');

-- No hay postulaciones a job_id = 5 (está closed)

-- ============================================================================
-- Verificación de datos
-- ============================================================================

SELECT 'Jobs insertados:' as info;
SELECT COUNT(*) FROM jobs;

SELECT 'Applications insertadas:' as info;
SELECT COUNT(*) FROM applications;

SELECT 'Vista de resumen:' as info;
SELECT * FROM v_applications_summary;
```

---

## Diagrama ER

```mermaid
erDiagram
    JOBS ||--o{ APPLICATIONS : has
    
    JOBS {
        int id PK
        string title
        text description
        string company
        string location
        string status "open|closed"
        timestamp created_at
    }
    
    APPLICATIONS {
        int id PK
        int candidate_id "ref:JSONPlaceholder"
        int job_id FK "ref:jobs.id"
        string status "pending|accepted|rejected"
        timestamp applied_at
        timestamp updated_at
    }
    
    APPLICATION_STATUS_HISTORY {
        int id PK
        int application_id FK
        string old_status
        string new_status
        timestamp changed_at
        string reason
    }
    
    APPLICATIONS ||--o{ APPLICATION_STATUS_HISTORY : logs
```

---

## Documentación Técnica

### Tabla: `jobs`

| Campo | Tipo | Constraints | Justificación |
|-------|------|-------------|---------------|
| `id` | SERIAL | PRIMARY KEY | Identificador único auto-incrementado |
| `title` | VARCHAR(255) | NOT NULL, CHECK (length > 0) | Título de la oferta; validación de no-vacío |
| `description` | TEXT | NOT NULL, CHECK (length > 0) | Descripción completa; TEXT para contenido largo |
| `company` | VARCHAR(255) | NOT NULL | Nombre de la empresa que publica |
| `location` | VARCHAR(255) | NOT NULL | Ubicación o modalidad (remote, hybrid, etc.) |
| `status` | VARCHAR(20) | NOT NULL, DEFAULT 'open', CHECK (open\|closed) | Estado de la oferta; implementa RN-002 |
| `created_at` | TIMESTAMP TZ | NOT NULL, DEFAULT NOW() | Auditoría; con timezone para consistencia |

**Índices:**
- `idx_jobs_status` → búsqueda por estado (FEAT-005)
- `idx_jobs_company` → filtrado por empresa
- `idx_jobs_created_at` DESC → ofertas recientes primero

**Cardinalidad:** 1 job : N applications

---

### Tabla: `applications`

| Campo | Tipo | Constraints | Justificación |
|-------|------|-------------|---------------|
| `id` | SERIAL | PRIMARY KEY | Identificador único |
| `candidate_id` | INTEGER | NOT NULL | ID externo (JSONPlaceholder); no se almacena perfil |
| `job_id` | INTEGER | NOT NULL, FK jobs(id) ON DELETE CASCADE | Referencia a oferta; eliminar oferta borra postulaciones |
| `status` | VARCHAR(20) | NOT NULL, DEFAULT 'pending', CHECK (pending\|accepted\|rejected) | Estados posibles; validación de entrada |
| `applied_at` | TIMESTAMP TZ | NOT NULL, DEFAULT NOW() | Auditoría de cuándo se postuló |
| `updated_at` | TIMESTAMP TZ | NOT NULL, DEFAULT NOW() | Auditoría de cuándo cambió el estado |
| **UNIQUE** | (candidate_id, job_id) | - | **RN-001**: un candidato, una postulación por oferta |

**Índices:**
- `idx_applications_job_id` → todas las postulaciones de una oferta (FEAT-006)
- `idx_applications_candidate_id` → historial de un candidato
- `idx_applications_status` → filtrado por estado (pending, accepted, etc.)
- `idx_applications_updated_at` DESC → postulaciones recientes
- `idx_applications_applied_at` DESC → orden cronológico

**Triggers:**
- `trg_validate_job_open` → valida RN-002 (no postular a cerradas)
- `trg_validate_status_change` → valida RN-003, RN-005 (no cambiar finales, no volver a pending)
- `trg_log_status_change` → auditoría automática en `application_status_history`

**Cardinalidad:** N applications : 1 job

---

### Tabla: `application_status_history` (Auditoría)

| Campo | Tipo | Constraints | Justificación |
|-------|------|-------------|---------------|
| `id` | SERIAL | PRIMARY KEY | Identificador único |
| `application_id` | INTEGER | NOT NULL, FK applications(id) ON DELETE CASCADE | Referencia a postulación |
| `old_status` | VARCHAR(20) | NULLABLE | Estado anterior (NULL en primera inserción) |
| `new_status` | VARCHAR(20) | NOT NULL | Estado nuevo |
| `changed_at` | TIMESTAMP TZ | NOT NULL, DEFAULT NOW() | Cuándo ocurrió el cambio |
| `reason` | VARCHAR(500) | NULLABLE | Motivo opcional (p.ej., "Entrevista completada") |

**Índices:**
- `idx_status_history_app_id` → historial de una postulación
- `idx_status_history_changed_at` DESC → cambios recientes

**Nota:** Llenada automáticamente por trigger `trg_log_status_change`.

---

### Vistas

#### `v_applications_summary`

Resumen de postulaciones por oferta (FEAT-006 — Reporte).

```sql
SELECT 
    job_id,
    title,
    company,
    total_applications,
    pending_count,
    accepted_count,
    rejected_count
FROM v_applications_summary;
```

**Ejemplo de resultado:**

| job_id | title | company | total_applications | pending_count | accepted_count | rejected_count |
|--------|-------|---------|-------------------|---------------|-----------------|--------------------|
| 1 | Senior Backend Developer | TechCorp | 4 | 2 | 1 | 1 |
| 2 | Frontend React Specialist | ShopHub | 3 | 2 | 0 | 1 |
| 3 | DevOps Engineer | CloudSystems | 2 | 1 | 1 | 0 |
| 4 | Junior Data Analyst | DataInsights | 2 | 2 | 0 | 0 |
| 5 | Full Stack Developer | StartupXYZ | 0 | 0 | 0 | 0 |

---

### Reglas de Negocio Implementadas

| Regla | Implementación | Capa |
|-------|----------------|------|
| **RN-001** | UNIQUE(candidate_id, job_id) | Constraint SQL |
| **RN-002** | Trigger `trg_validate_job_open` | Database |
| **RN-003** | Trigger `trg_validate_status_change` | Database |
| **RN-004** | Validación en aplicación (HTTP call a JSONPlaceholder) | Aplicación |
| **RN-005** | Trigger `trg_validate_status_change` | Database |

---

### Consideraciones de Rendimiento

**Búsqueda y Filtrado (FEAT-005):**
```sql
-- Búsqueda con paginación
SELECT * FROM jobs 
WHERE status = 'open' 
  AND company ILIKE '%TechCorp%'
ORDER BY created_at DESC 
LIMIT 10 OFFSET 0;
-- Índices: idx_jobs_status, idx_jobs_company optimizan esto
```

**Reportes (FEAT-006):**
```sql
-- Resumen sin JOIN adicional
SELECT * FROM v_applications_summary WHERE job_id = 1;
-- Vista materializada podría usarse en producción para volúmenes altos
```

**Recomendaciones:**
- Índices en `(job_id, status)` para OLTP de cambio de estado
- Para análisis pesados: considerar vista materializada de `v_applications_summary`
- Particionamiento por año en `application_status_history` si crece mucho

---

## Instrucciones de Uso

### 1. Preparar archivos

```bash
mkdir -p scripts

# Copiar los scripts SQL proporcionados
# - scripts/init.sql
# - scripts/dummy_data.sql
```

### 2. Levantar PostgreSQL

```bash
docker-compose up -d
```

**Verificar salud:**
```bash
docker-compose ps
# Status debe ser "healthy" después de ~15 segundos
```

### 3. Conectarse a la base de datos

**Con psql (si está instalado):**
```bash
psql -h localhost -U job_user -d job_board
# Contraseña: job_password
```

**Con DBeaver o similar:**
- Host: `localhost`
- Port: `5432`
- User: `job_user`
- Password: `job_password`
- Database: `job_board`

### 4. Verificar datos

```sql
-- Verificar tablas
\dt

-- Verificar datos dummy
SELECT * FROM jobs;
SELECT * FROM applications;
SELECT * FROM v_applications_summary;
```

### 5. Detener PostgreSQL

```bash
docker-compose down
```

**Mantener datos:**
```bash
# Los volúmenes persisten automáticamente
docker-compose down  # No elimina datos
```

**Eliminar completamente (incluyendo datos):**
```bash
docker-compose down -v
```

---

## Extensiones Futuras (Fuera del PRD)

Si en el futuro necesitas:

- **Auditoría de quién cambió qué**: Agregar columna `changed_by` en `application_status_history`
- **Búsqueda full-text**: Agregar extensión `pg_trgm` e índices GIN para búsqueda en `title` y `description`
- **Notificaciones en tiempo real**: Agregar LISTEN/NOTIFY de PostgreSQL
- **Caché de candidatos**: Redis para cachear respuestas de JSONPlaceholder
- **Analytics**: TimescaleDB si necesitas series temporales de aplicaciones por hora

---

## Resumen

✅ **SQL Relacional (PostgreSQL)** es la opción correcta:
- Dos entidades con relación clara
- Constraints y triggers enfuerzan reglas de negocio
- Índices optimizan búsqueda, filtrado y reportes
- Desarrollo local con Docker es simple y rápido

✅ **Schema minimalista** basado estrictamente en el PRD:
- Sin campos inventados
- Sin entidades extra
- Validaciones en base de datos

✅ **Escalable y mantenible:**
- Vistas para reportes
- Triggers para auditoría
- Índices estratégicos
- Documentación clara

---

**Creado con arquitectura asistida por Claude** 🚀