-- Enable realtime broadcasts for the project_dependencies table so the Flutter UI can listen to it
ALTER PUBLICATION supabase_realtime ADD TABLE project_dependencies;
