BEGIN;

REVOKE INSERT, UPDATE, DELETE
ON TABLE
  public.file_analyses,
  public.file_page_analyses
FROM service_role;

COMMIT;
