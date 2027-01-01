#! 2>nul & cls & "%~dp0jre\bin\java.exe" --source 17 -cp "%~dp0lib\h2.jar;%~dp0lib\mysql-connector-java-8.0.11.jar" "%~f0" "%~dp0." & pause & exit /b
// The line above is for cmd.exe; the rest is Java, run by the JDK that SET carries (source launcher, which skips a first
// line starting with "#!"). Put this file in SET's own folder (next to Start-SET.exe) and double-click it.
//
// It reads every draw SET has made (tables auslosungeinzel and auslosungteam: each entrant's order in its category)
// from SET's database, the integrated H2 file or the MySQL server set in props/set.properties, and writes them to
// so-do-SET.csv in the same folder. That file is imported on karatelamdong.com in "Boc tham & so do" > "Nhap so do tu
// SET", which lays the entrants on the lines as SET does. It only reads.

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.sql.*;
import java.util.*;

public class XuatSoDoSET {
  static final String SQL =
      "SELECT v.bezeichnung, k.katbez, '', a.pool, a.pos, n.name, n.geburt, c.bezeichnung, '' "
          + "FROM auslosungeinzel a JOIN veranstaltung v ON v.vernr = a.vernr JOIN kategorie k ON k.knr = a.knr "
          + "JOIN names n ON n.nnr = a.nnr LEFT JOIN verein c ON c.vereinnr = n.vereinnr "
          + "WHERE COALESCE(a.del, 0) = 0 "
          + "UNION ALL "
          + "SELECT v.bezeichnung, k.katbez, 't', a.pool, a.pos, '', NULL, c.bezeichnung, a.mannschaft "
          + "FROM auslosungteam a JOIN veranstaltung v ON v.vernr = a.vernr JOIN kategorie k ON k.knr = a.knr "
          + "LEFT JOIN verein c ON c.vereinnr = a.vereinnr "
          + "WHERE COALESCE(a.del, 0) = 0";

  static final String[] HEADER = {"event", "category", "team", "pool", "pos", "person", "birth", "club", "team_name"};

  public static void main(String[] args) throws Exception {
    Path dir = Paths.get(args.length > 0 ? args[0] : ".").toAbsolutePath().normalize();
    Properties p = new Properties();
    Path props = dir.resolve("props").resolve("set.properties");
    if (!Files.exists(props)) {
      System.out.println("Khong thay " + props + ".");
      System.out.println("Hay dat file nay vao thu muc cua SET (canh Start-SET.exe) roi chay lai.");
      return;
    }
    try (InputStream in = Files.newInputStream(props)) {
      p.load(in);
    }
    String name = p.getProperty("dbname", "wkv").trim();
    boolean local = !"network".equalsIgnoreCase(p.getProperty("database", "local").trim());
    Connection db;
    try {
      if (local) {
        Path file = dir.resolve("database").resolve(name);
        if (!Files.exists(Paths.get(file + ".mv.db"))) {
          System.out.println("Khong thay co so du lieu " + file + ".mv.db.");
          return;
        }
        db = DriverManager.getConnection(
            "jdbc:h2:file:" + file.toString().replace('\\', '/') + ";MODE=MySQL;IGNORECASE=TRUE;IFEXISTS=TRUE;ACCESS_MODE_DATA=r",
            "sa", "");
      } else {
        String url = "jdbc:mysql://" + p.getProperty("server", "localhost").trim() + ":" + p.getProperty("port", "3306").trim()
            + "/" + name + "?useUnicode=true&characterEncoding=UTF-8&serverTimezone=UTC&useSSL=false&allowPublicKeyRetrieval=true";
        String user = p.getProperty("username", "root").trim();
        try {
          db = DriverManager.getConnection(url, user, p.getProperty("password", ""));
        } catch (SQLException e) {
          Console console = System.console();
          if (console == null) throw e;
          char[] typed = console.readPassword("Mat khau MySQL cua tai khoan %s: ", user);
          db = DriverManager.getConnection(url, user, typed == null ? "" : new String(typed));
        }
      }
    } catch (SQLException e) {
      String m = String.valueOf(e.getMessage());
      if (local && (m.contains("locked") || m.contains("Locked") || m.contains("already in use") || m.contains("90020"))) {
        System.out.println("SET dang mo co so du lieu nay. Hay DONG SET, chay lai file nay, roi mo SET lai.");
      } else {
        System.out.println("Khong mo duoc co so du lieu cua SET: " + m);
      }
      return;
    }


    List<String[]> rows = new ArrayList<>();
    try (Connection c = db; Statement st = c.createStatement(); ResultSet rs = st.executeQuery(SQL)) {
      while (rs.next()) {
        String[] row = new String[HEADER.length];
        for (int i = 0; i < row.length; i++) {
          String v = rs.getString(i + 1);
          row[i] = v == null ? "" : v.trim();
        }
        if (row[6].length() > 10) row[6] = row[6].substring(0, 10);
        rows.add(row);
      }
    }
    rows.sort(Comparator.<String[], String>comparing(r -> r[0]).thenComparing(r -> r[1])
        .thenComparingInt(r -> Integer.parseInt(r[3])).thenComparingInt(r -> Integer.parseInt(r[4])));

    Path out = dir.resolve("so-do-SET.csv");
    try (Writer w = Files.newBufferedWriter(out, StandardCharsets.UTF_8)) {
      w.write(line(HEADER));
      for (String[] r : rows) w.write(line(r));
    }
    Set<String> events = new TreeSet<>();
    Set<String> categories = new TreeSet<>();
    for (String[] r : rows) {
      events.add(r[0]);
      categories.add(r[0] + "|" + r[1]);
    }
    System.out.println("Da xuat " + categories.size() + " so do (" + rows.size() + " VDV/doi, " + events.size() + " giai) vao:");
    System.out.println(out);
    System.out.println();
    System.out.println("Tren karatelamdong.com: Quan tri vien > Giai dau > Boc tham > Nhap so do tu SET.");
    try {
      new ProcessBuilder("explorer.exe", "/select," + out).start();
    } catch (IOException ignored) {
      // the path is printed above
    }
  }

  static String line(String[] fields) {
    StringBuilder b = new StringBuilder();
    for (int i = 0; i < fields.length; i++) {
      if (i > 0) b.append(';');
      b.append('"').append(fields[i].replace("\"", "\"\"")).append('"');
    }
    return b.append("\r\n").toString();
  }
}
