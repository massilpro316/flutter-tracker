-- Add new metrics columns to the project_dependencies table
ALTER TABLE public.project_dependencies
ADD COLUMN pub_points INTEGER,
ADD COLUMN likes INTEGER,
ADD COLUMN is_flutter_favorite BOOLEAN DEFAULT false,
ADD COLUMN last_published TIMESTAMPTZ,
ADD COLUMN supported_platforms TEXT[];
