--- migration:up
-- The widgets of a shop.
CREATE TABLE widgets (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL
);

CREATE INDEX widgets_name_index ON widgets (name);

--- migration:down
DROP TABLE widgets;

--- migration:end
