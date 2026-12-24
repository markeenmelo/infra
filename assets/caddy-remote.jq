def dials: .handler == "reverse_proxy" and any(.upstreams[]?; .dial | startswith($edge + ":"));
def strips: .handler == "headers" and (["Set-Cookie", "Clear-Site-Data"] - (.response.delete // []) | length == 0) and (.response.set["Content-Security-Policy"] // [] | any(test("sandbox")));
[ .. | objects | .routes? | arrays
  | [ .[] | select(has("match") | not) | .handle[]? ]
  | ([ to_entries[] | select(.value | dials) | .key ] | min) as $proxy
  | select($proxy != null)
  | ([ to_entries[] | select(.value | strips) | .key ] | min) as $strip
  | $strip != null and $strip < $proxy ]
| length > 0 and all
