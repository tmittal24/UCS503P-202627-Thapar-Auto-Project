-- Campus stops in route order. Replace these names with the real Thapar stops;
-- stop_order is the only geometry the matching algorithm uses.
INSERT INTO locations (id, name, stop_order) VALUES
  ('loc-main-gate',       'Main Gate',       1),
  ('loc-hostel-a',        'Hostel A',        2),
  ('loc-hostel-b',        'Hostel B',        3),
  ('loc-academic-block',  'Academic Block',  4),
  ('loc-library',         'Library',         5),
  ('loc-sports-complex',  'Sports Complex',  6);
