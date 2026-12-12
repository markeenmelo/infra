def strips: .handler == "headers" and ((.request.replace.Cookie // []) | length > 0);
def routes_ok($seen):
  reduce .[] as $r ({ seen: $seen, ok: true };
    .seen as $before
    | reduce ($r.handle // [])[] as $h (.;
        if ($h | strips) then .seen = true
        elif $h.handler == "reverse_proxy" then
          .ok = (.ok and (.seen or ([$h.upstreams[]?.dial] | length > 0 and all(. == $auth))))
        elif $h.handler == "subroute" then
          .seen as $s | .ok = (.ok and ($h.routes // [] | routes_ok($s)))
        else . end)
    | if $r | has("match") then .seen = $before else . end)
  | .ok;
[ .apps.http.servers[] | .routes // [] | routes_ok(false) ] | all
