def aborts: any(.. | objects; .handler == "static_response" and .abort == true);
def limits($l): any(.match[]?; .host == [$l.host] and .remote_ip.ranges == $l.ranges and .not == [{ path: $l.paths }]);
def serves($l): any(.match[]?; (.host // [] | any(.[]; . == $l.host)) and (has("remote_ip") | not));
[ .. | objects | .routes? | arrays ] as $lists
| all($limits[]; . as $l
    | any($lists[];
        ([ to_entries[] | select(.value | limits($l) and aborts) | .key ] | min) as $abort
        | ([ to_entries[] | select(.value | serves($l)) | .key ] | min) as $app
        | $abort != null and $app != null and $abort < $app))
