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