xquery version "1.0";

import module namespace config = "http://betamasaheft.eu/parser/config" at "modules/config.xqm";
(: Override global watchdog query-timeout (BetMas#271); positive ms only. :)
declare option exist:timeout "600000";
declare option exist:serialize "method=xhtml media-type=text/html indent=yes";

let $data-collection := '/db/apps/parser/morpho'


let $start-time := util:system-time()
let $reindex := xmldb:reindex($data-collection)
let $runtime-ms := ((util:system-time() - $start-time)
                   div xs:dayTimeDuration('PT1S'))  * 1000

return
<html>
    <head>
       <title>Reindex</title>
    </head>
    <body>
    <h1>Reindex</h1>
    <p>The index for {$data-collection} was updated in  {$runtime-ms} milliseconds.</p>
    </body>
</html>
