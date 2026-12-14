import java.io.ByteArrayInputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import javax.xml.parsers.DocumentBuilderFactory;

/**
 * Patches eXist-db's WEB-INF/web.xml at app-image build time so we stay in sync
 * with upstream eXist upgrades instead of vendoring the full 400+ line file:
 *
 *   - xquery-submission = disabled
 *   - xupdate-submission = disabled
 *     (disabled rather than authenticated: eXist 6.4.1 RESTServer compares
 *      subject.getId() against GUEST_GROUP_ID=1048574 == ADMIN_ACCOUNT_ID
 *      instead of GUEST_ACCOUNT_ID=1048573, so `authenticated` blocks admin
 *      with 403 while letting guest:guest through with 200. Stored .xq/.xql
 *      resources and authenticated XML-RPC are unaffected by `disabled`.)
 *   - useDefaultUser = false (prohibits anonymous/guest XML-RPC access)
 */
public final class HardenWebXml {
    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            System.err.println("Usage: HardenWebXml <input-web.xml> <output-web.xml>");
            System.exit(2);
        }
        String xml = Files.readString(Path.of(args[0]), StandardCharsets.UTF_8);
        xml = setInitParam(xml, "xquery-submission", "disabled");
        xml = setInitParam(xml, "xupdate-submission", "disabled");
        xml = setInitParam(xml, "useDefaultUser", "false");

        // Fail the build if the result is not well-formed XML.
        DocumentBuilderFactory dbf = DocumentBuilderFactory.newInstance();
        dbf.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        dbf.newDocumentBuilder().parse(new ByteArrayInputStream(xml.getBytes(StandardCharsets.UTF_8)));

        Files.writeString(Path.of(args[1]), xml, StandardCharsets.UTF_8);
    }

    private static String setInitParam(String xml, String name, String value) {
        Pattern pat = Pattern.compile(
            "(<param-name>" + Pattern.quote(name) + "</param-name>\\s*<param-value>)[^<]+(</param-value>)"
        );
        Matcher m = pat.matcher(xml);
        int count = 0;
        StringBuilder sb = new StringBuilder();
        while (m.find()) {
            count++;
            m.appendReplacement(sb, Matcher.quoteReplacement(m.group(1) + value + m.group(2)));
        }
        m.appendTail(sb);
        if (count != 1) {
            throw new IllegalStateException(
                "Expected exactly 1 <init-param> named '" + name + "' in web.xml, found " + count
            );
        }
        return sb.toString();
    }
}
