-- Match the refdb: postgis lives in the schema extensions, and topology and
-- the tiger geocoder are not installed. The postgis image creates them in the
-- public schema, so drop them and create postgis again in extensions. This
-- only runs on a new, empty database.
DROP EXTENSION IF EXISTS postgis_tiger_geocoder, postgis_topology, fuzzystrmatch, postgis CASCADE;

CREATE SCHEMA IF NOT EXISTS extensions;

CREATE EXTENSION postgis SCHEMA extensions;

-- Add extensions to the search path, so that MapServer finds the postgis functions.
ALTER USER postgres SET SEARCH_PATH TO public, extensions, "$user";
