std = "lua51"
read_globals = { "rex" }
max_line_length = 100

files["spec/"] = { std = "+busted" }
files["spec/support/"] = { std = "+busted", globals = { "rex" } }
