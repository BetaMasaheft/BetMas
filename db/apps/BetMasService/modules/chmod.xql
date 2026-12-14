xquery version "3.1";
declare namespace exist = "http://exist.sourceforge.net/NS/exist";
(: Override global watchdog query-timeout (BetMas#271); positive ms only. :)
declare option exist:timeout "1800000";

for $collection in ('/db/rdf/manuscripts')
let $tmp :=
 for $file in collection($collection)
 let $uri := document-uri($file)
let $a := sm:chown($uri, 'BetaMasaheftAdmin')
let $b := sm:chmod($uri, 'rwxrwxrw-')
let $c := sm:chgrp($uri, 'Cataloguers')

   return ()
return     'job done'


