-- Helix picker style: "> " before the hovered entry, two spaces otherwise.
Entity:children_add(function(self)
	return ui.Span(self._file.is_hovered and "> " or "  ")
end, 500)

-- Trailing "/" on directories.
Entity:children_add(function(self)
	return ui.Span(self._file.cha.is_dir and "/" or "")
end, 4500)
