def aborts: any(.. | objects; .handler == "static_response" and .abort == true);
def confines($c): any(.match[]?; .remote_ip.ranges == $c.ranges and ((.not // []) | length == 1 and ((.[0].host // []) | sort) == ($c.hosts | sort)));
def opens($c): any(.match[]?; (has("remote_ip") | not) and (((.host // []) - $c.hosts) | length > 0));
[ .. | objects | .routes? | arrays ] as $lists
| all($clients[]; . as $c
    | any($lists[];
        ([ to_entries[] | select(.value | confines($c) and aborts) | .key ] | min) as $abort
        | ([ to_entries[] | select(.value | opens($c)) | .key ] | min) as $app
        | $abort != null and $app != null and $abort < $app))
