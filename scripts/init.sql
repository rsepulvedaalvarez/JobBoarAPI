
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