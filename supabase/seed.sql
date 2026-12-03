-- Same catalog as Salesforce (scripts/apex/seed.apex). Re-run safe.
insert into public.parts (part_code, name, unit_cost, compatible_families) values
  ('P-WM-MOTOR',  'Drum Motor',          4200, '{Washer}'),
  ('P-WM-PUMP',   'Drain Pump',          1100, '{Washer}'),
  ('P-WM-GASKET', 'Door Gasket',          650, '{Washer}'),
  ('P-AC-COMP',   'Inverter Compressor', 9800, '{AC}'),
  ('P-AC-PCB',    'PCB Control Board',   3500, '{AC,Refrigerator}'),
  ('P-AC-FAN',    'Fan Motor',           1800, '{AC}'),
  ('P-RF-THERMO', 'Thermostat',           900, '{Refrigerator}'),
  ('P-RF-GAS',    'Gas Refill Kit',      1500, '{AC,Refrigerator}')
on conflict (part_code) do update
  set name = excluded.name, unit_cost = excluded.unit_cost, compatible_families = excluded.compatible_families;

-- Stock per warehouse. Deliberate gaps to exercise backorders:
--   P-AC-COMP is out of stock in DEL, P-WM-MOTOR has only 1 left in CHN.
insert into public.stock (part_code, warehouse, on_hand) values
  ('P-WM-MOTOR',  'CHN',  1), ('P-WM-MOTOR',  'DEL',  6), ('P-WM-MOTOR',  'MUM',  8),
  ('P-WM-PUMP',   'CHN', 20), ('P-WM-PUMP',   'DEL', 15), ('P-WM-PUMP',   'MUM', 25),
  ('P-WM-GASKET', 'CHN', 40), ('P-WM-GASKET', 'DEL', 30), ('P-WM-GASKET', 'MUM', 35),
  ('P-AC-COMP',   'CHN',  5), ('P-AC-COMP',   'DEL',  0), ('P-AC-COMP',   'MUM',  4),
  ('P-AC-PCB',    'CHN', 12), ('P-AC-PCB',    'DEL', 10), ('P-AC-PCB',    'MUM', 14),
  ('P-AC-FAN',    'CHN', 18), ('P-AC-FAN',    'DEL', 12), ('P-AC-FAN',    'MUM', 16),
  ('P-RF-THERMO', 'CHN', 22), ('P-RF-THERMO', 'DEL', 20), ('P-RF-THERMO', 'MUM', 24),
  ('P-RF-GAS',    'CHN', 30), ('P-RF-GAS',    'DEL', 25), ('P-RF-GAS',    'MUM', 28)
on conflict (part_code, warehouse) do update set on_hand = excluded.on_hand;
