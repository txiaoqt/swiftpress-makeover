BEGIN;

REVOKE ALL PRIVILEGES
ON TABLE
  public.file_analyses,
  public.file_page_analyses
FROM service_role;

COMMIT;
