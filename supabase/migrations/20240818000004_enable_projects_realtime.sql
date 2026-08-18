-- Enable realtime broadcasts for the projects table so the Sidebar can listen to it
ALTER PUBLICATION supabase_realtime ADD TABLE projects;
