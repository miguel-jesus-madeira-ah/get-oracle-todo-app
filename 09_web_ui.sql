-- =============================================================================
-- 09_web_ui.sql
-- Legacy "mod_plsql" / PL/SQL Web Toolkit UI for the Todo app.
--
-- This is the pre-APEX way Oracle shops built web UIs: PL/SQL packages emit
-- HTML with the OWA toolkit (htp/htf/owa_util/owa_cookie), and a gateway maps
-- URLs to procedures. Here the gateway is ORDS (RESTful modules), so NO APEX is
-- required -- just the database + ORDS.
--
-- Everything is authored as code: run this script and the UI is live at
--     http://localhost:8181/ords/todo/ui/home
-- Reuses TODO_PKG (business ops), TODO_UI_AUTH (login/roles) and TODO_UI_PKG
-- (helpers). Several business rules are ALSO enforced here in the UI layer on
-- purpose (see README_WEBUI.md for the answer key).
--
-- Run after 01-08. Idempotent (CREATE OR REPLACE + guarded DDL + module reset).
-- =============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

-- ----------------------------------------------------------------------------
-- Session store (classic cookie-based sessions, validated server-side).
-- ----------------------------------------------------------------------------
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_tables WHERE table_name = 'TODO_WEB_SESSIONS';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE todo_web_sessions (
        token      VARCHAR2(64)  NOT NULL,
        user_id    NUMBER(10)    NOT NULL,
        username   VARCHAR2(50)  NOT NULL,
        is_admin   CHAR(1)       DEFAULT 'N' NOT NULL,
        created_at TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
        expires_at TIMESTAMP     NOT NULL,
        CONSTRAINT pk_todo_web_sessions PRIMARY KEY (token)
      )]';
  END IF;
END;
/

-- ----------------------------------------------------------------------------
-- TODO_WEB: the page-rendering package.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE TODO_WEB AS
  -- Auth / session
  PROCEDURE login    (p_msg IN VARCHAR2 DEFAULT NULL);
  PROCEDURE do_login (p_username IN VARCHAR2 DEFAULT NULL, p_password IN VARCHAR2 DEFAULT NULL);
  PROCEDURE logout;
  -- Pages
  PROCEDURE home;
  PROCEDURE list_todos(p_status IN VARCHAR2 DEFAULT NULL, p_category IN VARCHAR2 DEFAULT NULL,
                      p_priority IN VARCHAR2 DEFAULT NULL, p_overdue IN VARCHAR2 DEFAULT NULL,
                      p_msg IN VARCHAR2 DEFAULT NULL);
  PROCEDURE todo_form(p_id IN VARCHAR2 DEFAULT NULL, p_err IN VARCHAR2 DEFAULT NULL);
  PROCEDURE save     (p_id IN VARCHAR2 DEFAULT NULL, p_title IN VARCHAR2 DEFAULT NULL,
                      p_category_id IN VARCHAR2 DEFAULT NULL, p_parent_id IN VARCHAR2 DEFAULT NULL,
                      p_priority IN VARCHAR2 DEFAULT NULL, p_status IN VARCHAR2 DEFAULT NULL,
                      p_due_date IN VARCHAR2 DEFAULT NULL, p_description IN VARCHAR2 DEFAULT NULL);
  PROCEDURE complete (p_id IN VARCHAR2 DEFAULT NULL);
  PROCEDURE cancel   (p_id IN VARCHAR2 DEFAULT NULL);
  PROCEDURE subtasks (p_id IN VARCHAR2 DEFAULT NULL);
  PROCEDURE category_list    (p_msg IN VARCHAR2 DEFAULT NULL);
  PROCEDURE category_save    (p_id IN VARCHAR2 DEFAULT NULL, p_name IN VARCHAR2 DEFAULT NULL,
                              p_description IN VARCHAR2 DEFAULT NULL);
  PROCEDURE category_delete  (p_id IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit;
END TODO_WEB;
/

CREATE OR REPLACE PACKAGE BODY TODO_WEB AS

  c_base CONSTANT VARCHAR2(40) := '/ords/todo/ui/';

  TYPE t_ctx IS RECORD (user_id NUMBER, username VARCHAR2(50), is_admin CHAR(1));

  -- ---- small helpers ------------------------------------------------------
  FUNCTION esc(p IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN RETURN htf.escape_sc(p); END;

  -- Server-side redirect. owa_util.redirect_url emits the "Location" header, but
  -- ORDS's RESTful PL/SQL handlers default the HTTP status to 200 -- and browsers
  -- ignore "Location" unless the status is 3xx. So set a 302 status line first
  -- (leaving the header block open) and let redirect_url close it.
  PROCEDURE go(p_url IN VARCHAR2) IS
  BEGIN
    owa_util.status_line(nstatus => 302, creason => 'Found', bclose_header => FALSE);
    owa_util.redirect_url(p_url);
  END go;

  FUNCTION cur_token RETURN VARCHAR2 IS
    c owa_cookie.cookie;
  BEGIN
    c := owa_cookie.get('TODO_SESS');
    IF c.num_vals >= 1 THEN RETURN c.vals(1); END IF;
    RETURN NULL;
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END cur_token;

  FUNCTION ctx RETURN t_ctx IS
    r t_ctx;
    v_tok VARCHAR2(64) := cur_token;
  BEGIN
    IF v_tok IS NULL THEN RETURN r; END IF;
    SELECT user_id, username, is_admin
      INTO r.user_id, r.username, r.is_admin
      FROM todo_web_sessions
     WHERE token = v_tok AND expires_at > SYSTIMESTAMP;
    RETURN r;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN r;
  END ctx;

  PROCEDURE page_head(p_title IN VARCHAR2, p_ctx IN t_ctx, p_msg IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    owa_util.mime_header('text/html', FALSE);
    owa_util.http_header_close;
    htp.p('<!DOCTYPE html><html><head><meta charset="utf-8"><title>'||esc(p_title)||' - Todo Manager</title>');
    htp.p('<style>
      body{font-family:Verdana,Arial,sans-serif;font-size:13px;margin:0;background:#eef1f5;color:#222;}
      .top{background:#2f4a6d;color:#fff;padding:8px 14px;}
      .top a{color:#cfe0f5;text-decoration:none;margin-right:14px;}
      .top a:hover{text-decoration:underline;}
      .top .who{float:right;color:#bcd;}
      .wrap{padding:16px 22px;}
      h1{font-size:18px;color:#2f4a6d;border-bottom:2px solid #2f4a6d;padding-bottom:4px;}
      table{border-collapse:collapse;background:#fff;box-shadow:0 1px 2px #bbb;}
      th,td{border:1px solid #cbd3dd;padding:5px 9px;text-align:left;}
      th{background:#dbe4f0;}
      .card{display:inline-block;background:#fff;border:1px solid #cbd3dd;border-radius:4px;
            padding:12px 20px;margin:6px 10px 6px 0;min-width:90px;text-align:center;}
      .card .n{font-size:26px;font-weight:bold;}
      .card.open .n{color:#1256a0;} .card.overdue .n{color:#b71c1c;} .card.done .n{color:#2e7d32;}
      .btn{background:#2f4a6d;color:#fff;border:0;padding:4px 10px;border-radius:3px;cursor:pointer;}
      .btn.warn{background:#b71c1c;} .btn.mut{background:#777;}
      a.act{color:#1256a0;}
      form.inline{display:inline;margin:0;}
      .msg{background:#e6f4e6;border:1px solid #93c893;padding:6px 10px;margin:8px 0;border-radius:3px;}
      .err{background:#fdecea;border:1px solid #e0a3a0;padding:6px 10px;margin:8px 0;border-radius:3px;}
      .p5{background:#b71c1c;color:#fff;} .p4{background:#ef6c00;color:#fff;} .p3{background:#f9a825;}
      .p2{background:#c0ca33;} .p1{background:#9e9e9e;color:#fff;}
      .pill{display:inline-block;min-width:16px;text-align:center;border-radius:3px;padding:1px 6px;font-weight:bold;}
      tr.overdue td{background:#fff8e1;}
      label{display:inline-block;width:120px;vertical-align:top;color:#333;}
      input,select,textarea{font-family:inherit;font-size:13px;padding:3px;margin:3px 0;}
    </style></head><body>');
    -- nav bar
    htp.p('<div class="top">');
    IF p_ctx.user_id IS NOT NULL THEN
      htp.p('<a href="'||c_base||'home">Dashboard</a>');
      htp.p('<a href="'||c_base||'todos">Todos</a>');
      htp.p('<a href="'||c_base||'todo">New Todo</a>');
      IF p_ctx.is_admin = 'Y' THEN
        htp.p('<a href="'||c_base||'categories">Categories</a>');
        htp.p('<a href="'||c_base||'audit">Audit Log</a>');
      END IF;
      htp.p('<span class="who">'||esc(p_ctx.username)||
            CASE WHEN p_ctx.is_admin='Y' THEN ' (admin)' END||
            ' &middot; <a href="'||c_base||'logout">Logout</a></span>');
    ELSE
      htp.p('Todo Manager');
    END IF;
    htp.p('</div><div class="wrap">');
    IF p_msg IS NOT NULL THEN htp.p('<div class="msg">'||esc(p_msg)||'</div>'); END IF;
  END page_head;

  PROCEDURE page_foot IS
  BEGIN
    htp.p('</div></body></html>');
  END page_foot;

  PROCEDURE prio_pill(p IN NUMBER) IS
  BEGIN
    htp.p('<span class="pill p'||p||'">'||p||'</span>');
  END prio_pill;

  -- Redirect to a page carrying a (url-encoded) message.
  PROCEDURE go_msg(p_page IN VARCHAR2, p_msg IN VARCHAR2) IS
  BEGIN
    go(c_base||p_page||'?msg='||utl_url.escape(p_msg, TRUE));
  END go_msg;

  -- ---- auth ---------------------------------------------------------------
  PROCEDURE login(p_msg IN VARCHAR2 DEFAULT NULL) IS
    v_empty t_ctx;
  BEGIN
    page_head('Sign in', v_empty);
    htp.p('<h1>Sign in</h1>');
    IF p_msg IS NOT NULL THEN htp.p('<div class="err">'||esc(p_msg)||'</div>'); END IF;
    htp.p('<form method="post" action="'||c_base||'do-login">');
    htp.p('<p><label>Username</label><input name="p_username" autofocus></p>');
    htp.p('<p><label>Password</label><input name="p_password" type="password"></p>');
    htp.p('<p><label></label><button class="btn" type="submit">Sign in</button></p>');
    htp.p('</form>');
    htp.p('<p style="color:#888">Try alice/alice123 (admin), bob/bob123, dave/dave123.</p>');
    page_foot;
  END login;

  PROCEDURE do_login(p_username IN VARCHAR2 DEFAULT NULL, p_password IN VARCHAR2 DEFAULT NULL) IS
    v_tok VARCHAR2(64);
  BEGIN
    IF TODO_UI_AUTH.authenticate(p_username, p_password) THEN
      v_tok := RAWTOHEX(SYS_GUID());
      INSERT INTO todo_web_sessions (token, user_id, username, is_admin, expires_at)
      SELECT v_tok, id, username, is_admin, SYSTIMESTAMP + INTERVAL '8' HOUR
        FROM users WHERE UPPER(username) = UPPER(p_username);
      COMMIT;
      owa_cookie.send('TODO_SESS', v_tok, path => '/ords/');
      go(c_base||'home');
    ELSE
      login(p_msg => 'Invalid username or password.');
    END IF;
  END do_login;

  PROCEDURE logout IS
    v_tok VARCHAR2(64) := cur_token;
  BEGIN
    IF v_tok IS NOT NULL THEN
      DELETE FROM todo_web_sessions WHERE token = v_tok; COMMIT;
    END IF;
    -- expire the cookie
    owa_cookie.send('TODO_SESS', 'x', expires => SYSDATE - 1, path => '/ords/');
    go(c_base||'login');
  END logout;

  -- ---- dashboard ----------------------------------------------------------
  PROCEDURE home IS
    v t_ctx := ctx;
    v_open NUMBER; v_over NUMBER; v_done NUMBER;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    SELECT open_count, overdue_count, done_count
      INTO v_open, v_over, v_done
      FROM vw_todo_dashboard WHERE user_id = v.user_id;

    page_head('Dashboard', v);
    htp.p('<h1>Dashboard &mdash; '||esc(v.username)||'</h1>');
    htp.p('<div class="card open"><div class="n">'||v_open||'</div>Open</div>');
    htp.p('<div class="card overdue"><div class="n">'||v_over||'</div>Overdue</div>');
    htp.p('<div class="card done"><div class="n">'||v_done||'</div>Done</div>');

    htp.p('<h1 style="margin-top:22px">Team leaderboard</h1>');
    htp.p('<table><tr><th>#</th><th>User</th><th>Points</th><th>Streak</th>'||
          '<th>Done</th><th>Active</th><th>Completion %</th></tr>');
    FOR r IN (
      SELECT username, total_points, current_streak, done_count, active_count, completion_pct,
             RANK() OVER (ORDER BY total_points DESC) rnk
        FROM vw_user_completion_stats ORDER BY total_points DESC
    ) LOOP
      htp.p('<tr><td>'||r.rnk||'</td><td>'||esc(r.username)||'</td><td>'||r.total_points||
            '</td><td>'||r.current_streak||'</td><td>'||r.done_count||'</td><td>'||
            r.active_count||'</td><td>'||NVL(TO_CHAR(r.completion_pct),'0')||'</td></tr>');
    END LOOP;
    htp.p('</table>');
    page_foot;
  END home;

  -- ---- todo list ----------------------------------------------------------
  PROCEDURE list_todos(p_status IN VARCHAR2 DEFAULT NULL, p_category IN VARCHAR2 DEFAULT NULL,
                  p_priority IN VARCHAR2 DEFAULT NULL, p_overdue IN VARCHAR2 DEFAULT NULL,
                  p_msg IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    page_head('Todos', v, p_msg);
    htp.p('<h1>Active todos</h1>');

    -- filter form (GET) -- filtering logic lives in this UI page
    htp.p('<form method="get" action="'||c_base||'todos" style="margin-bottom:10px">');
    htp.p('Status <select name="p_status"><option value="">(any)</option>');
    FOR s IN (SELECT column_value st FROM TABLE(sys.odcivarchar2list('OPEN','IN_PROGRESS'))) LOOP
      htp.p('<option'||CASE WHEN p_status=s.st THEN ' selected' END||'>'||s.st||'</option>');
    END LOOP;
    htp.p('</select> Category <select name="p_category"><option value="">(any)</option>');
    FOR c IN (SELECT name FROM categories ORDER BY name) LOOP
      htp.p('<option'||CASE WHEN p_category=c.name THEN ' selected' END||'>'||esc(c.name)||'</option>');
    END LOOP;
    htp.p('</select> Priority <select name="p_priority"><option value="">(any)</option>');
    FOR i IN 1..5 LOOP
      htp.p('<option'||CASE WHEN p_priority=TO_CHAR(i) THEN ' selected' END||'>'||i||'</option>');
    END LOOP;
    htp.p('</select> <label style="width:auto"><input type="checkbox" name="p_overdue" value="Y"'||
          CASE WHEN p_overdue='Y' THEN ' checked' END||'> overdue only</label> ');
    htp.p('<button class="btn" type="submit">Filter</button></form>');

    htp.p('<table><tr><th>P</th><th>Title</th><th>Status</th><th>Owner</th><th>Category</th>'||
          '<th>Due</th><th>Parent</th><th>Actions</th></tr>');
    FOR t IN (
      SELECT id, title, priority, status, due_date, owner, category, parent_title, is_overdue
        FROM vw_active_todos
       WHERE (p_status   IS NULL OR status    = p_status)
         AND (p_category IS NULL OR category  = p_category)
         AND (p_priority IS NULL OR priority  = TO_NUMBER(p_priority))
         AND (p_overdue  IS NULL OR is_overdue = p_overdue)
       ORDER BY priority DESC, due_date NULLS LAST, id
    ) LOOP
      htp.p('<tr'||CASE WHEN t.is_overdue='Y' THEN ' class="overdue"' END||'><td>');
      prio_pill(t.priority);
      htp.p('</td><td><a class="act" href="'||c_base||'todo?p_id='||t.id||'">'||esc(t.title)||'</a></td>');
      htp.p('<td>'||t.status||'</td><td>'||esc(t.owner)||'</td><td>'||esc(t.category)||'</td>');
      htp.p('<td>'||CASE WHEN t.is_overdue='Y' THEN '<b style="color:#b71c1c">' END||
            NVL(TO_CHAR(t.due_date,'YYYY-MM-DD'),'-')||
            CASE WHEN t.is_overdue='Y' THEN '</b>' END||'</td>');
      htp.p('<td>'||esc(NVL(t.parent_title,'-'))||'</td>');
      -- row actions -> POST to package procs
      htp.p('<td>');
      htp.p('<form class="inline" method="post" action="'||c_base||'complete"><input type="hidden" name="p_id" value="'||t.id||'"><button class="btn" title="Complete">Done</button></form> ');
      htp.p('<form class="inline" method="post" action="'||c_base||'cancel"><input type="hidden" name="p_id" value="'||t.id||'"><button class="btn mut" title="Cancel">Cancel</button></form> ');
      htp.p('<a class="act" href="'||c_base||'subtasks?p_id='||t.id||'">Subtasks</a>');
      htp.p('</td></tr>');
    END LOOP;
    htp.p('</table>');
    page_foot;
  END list_todos;

  -- ---- todo form (create / edit) ------------------------------------------
  PROCEDURE todo_form(p_id IN VARCHAR2 DEFAULT NULL, p_err IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
    v_id      NUMBER := CASE WHEN p_id IS NOT NULL THEN TO_NUMBER(p_id) END;
    v_title   todos.title%TYPE; v_desc todos.description%TYPE;
    v_cat     todos.category_id%TYPE; v_par todos.parent_id%TYPE;
    v_prio    todos.priority%TYPE; v_status todos.status%TYPE; v_due todos.due_date%TYPE;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    IF v_id IS NOT NULL THEN
      SELECT title, description, category_id, parent_id, priority, status, due_date
        INTO v_title, v_desc, v_cat, v_par, v_prio, v_status, v_due
        FROM todos WHERE id = v_id;
    ELSE
      v_prio := 3; v_status := 'OPEN';
    END IF;

    page_head(CASE WHEN v_id IS NULL THEN 'New todo' ELSE 'Edit todo' END, v);
    htp.p('<h1>'||CASE WHEN v_id IS NULL THEN 'New todo' ELSE 'Edit todo #'||v_id END||'</h1>');
    IF p_err IS NOT NULL THEN htp.p('<div class="err">'||esc(p_err)||'</div>'); END IF;

    htp.p('<form method="post" action="'||c_base||'save">');
    htp.p('<input type="hidden" name="p_id" value="'||NVL(TO_CHAR(v_id),'')||'">');
    htp.p('<p><label>Title</label><input name="p_title" size="50" value="'||esc(v_title)||'"></p>');
    htp.p('<p><label>Category</label><select name="p_category_id"><option value="">(none)</option>');
    FOR c IN (SELECT id, name FROM categories ORDER BY name) LOOP
      htp.p('<option value="'||c.id||'"'||CASE WHEN c.id=v_cat THEN ' selected' END||'>'||esc(c.name)||'</option>');
    END LOOP;
    htp.p('</select></p>');
    htp.p('<p><label>Parent (subtask of)</label><select name="p_parent_id"><option value="">(none)</option>');
    FOR t IN (SELECT id, title FROM todos WHERE (v_id IS NULL OR id <> v_id) ORDER BY title) LOOP
      htp.p('<option value="'||t.id||'"'||CASE WHEN t.id=v_par THEN ' selected' END||'>'||esc(t.title)||'</option>');
    END LOOP;
    htp.p('</select></p>');
    htp.p('<p><label>Priority</label><select name="p_priority">');
    FOR i IN 1..5 LOOP htp.p('<option'||CASE WHEN i=v_prio THEN ' selected' END||'>'||i||'</option>'); END LOOP;
    htp.p('</select></p>');
    IF v_id IS NOT NULL THEN
      htp.p('<p><label>Status</label><select name="p_status">');
      FOR s IN (SELECT column_value st FROM TABLE(sys.odcivarchar2list('OPEN','IN_PROGRESS','DONE','CANCELLED'))) LOOP
        htp.p('<option'||CASE WHEN s.st=v_status THEN ' selected' END||'>'||s.st||'</option>');
      END LOOP;
      htp.p('</select> <span style="color:#888">(marking DONE requires all subtasks done)</span></p>');
    END IF;
    htp.p('<p><label>Due date</label><input type="date" name="p_due_date" value="'||
          NVL(TO_CHAR(v_due,'YYYY-MM-DD'),'')||'"></p>');
    htp.p('<p><label>Description</label><textarea name="p_description" rows="3" cols="48">'||
          esc(v_desc)||'</textarea></p>');
    htp.p('<p><label></label><button class="btn" type="submit">Save</button> '||
          '<a href="'||c_base||'todos">Cancel</a></p>');
    htp.p('</form>');
    page_foot;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN go_msg('todos','Todo not found.');
  END todo_form;

  PROCEDURE save(p_id IN VARCHAR2 DEFAULT NULL, p_title IN VARCHAR2 DEFAULT NULL,
                 p_category_id IN VARCHAR2 DEFAULT NULL, p_parent_id IN VARCHAR2 DEFAULT NULL,
                 p_priority IN VARCHAR2 DEFAULT NULL, p_status IN VARCHAR2 DEFAULT NULL,
                 p_due_date IN VARCHAR2 DEFAULT NULL, p_description IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
    v_due  DATE := CASE WHEN p_due_date IS NOT NULL THEN TO_DATE(p_due_date,'YYYY-MM-DD') END;
    v_new  NUMBER;
    v_active NUMBER; v_max NUMBER;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    TODO_PKG.set_current_user(v.username);       -- audit attribution (per request)

    IF p_id IS NULL THEN
      -- UI-LAYER DUPLICATE of the active-todo cap (also enforced in add_todo).
      v_active := TODO_UI_PKG.active_todo_count(v.user_id);
      v_max    := TODO_UI_PKG.max_active_todos;
      IF v_active >= v_max THEN
        todo_form(p_id => NULL,
          p_err => 'You already have '||v_active||' active todos (limit '||v_max||').');
        RETURN;
      END IF;
      v_new := TODO_PKG.add_todo(
                 p_user_id => v.user_id, p_title => p_title,
                 p_category_id => TO_NUMBER(p_category_id), p_parent_id => TO_NUMBER(p_parent_id),
                 p_priority => TO_NUMBER(p_priority), p_due_date => v_due, p_description => p_description);
      go_msg('todos','Todo created.');
    ELSE
      -- UI-LAYER DUPLICATE of the parent/child completion rule.
      IF p_status = 'DONE' AND TODO_UI_PKG.has_open_children(TO_NUMBER(p_id)) = 'Y' THEN
        todo_form(p_id => p_id, p_err => 'This todo has unfinished subtasks; it cannot be DONE yet.');
        RETURN;
      END IF;
      TODO_UI_PKG.update_todo(
        p_todo_id => TO_NUMBER(p_id), p_title => p_title,
        p_category_id => TO_NUMBER(p_category_id), p_parent_id => TO_NUMBER(p_parent_id),
        p_priority => TO_NUMBER(p_priority), p_due_date => v_due,
        p_description => p_description, p_status => p_status);
      go_msg('todos','Todo updated.');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      -- translate the DB exception into a friendly form error (UI concern)
      todo_form(p_id => p_id, p_err => SQLERRM);
  END save;

  PROCEDURE complete(p_id IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    TODO_PKG.set_current_user(v.username);
    TODO_PKG.complete_todo(TO_NUMBER(p_id));
    go_msg('todos','Todo completed. Nice work!');
  EXCEPTION
    WHEN OTHERS THEN go_msg('todos', SQLERRM);   -- e.g. ORA-20010 open children
  END complete;

  PROCEDURE cancel(p_id IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    TODO_PKG.set_current_user(v.username);
    TODO_PKG.cancel_todo(TO_NUMBER(p_id));
    go_msg('todos','Todo (and open subtasks) cancelled.');
  EXCEPTION
    WHEN OTHERS THEN go_msg('todos', SQLERRM);
  END cancel;

  -- ---- subtask hierarchy (pipelined CONNECT BY) ---------------------------
  PROCEDURE subtasks(p_id IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    page_head('Subtasks', v);
    htp.p('<h1>Todo hierarchy</h1>');
    htp.p('<table><tr><th>Depth</th><th>Title</th><th>Status</th><th>P</th><th>Owner</th></tr>');
    FOR d IN (SELECT depth, title, status, priority, owner
                FROM TABLE(fn_todo_descendants(TO_NUMBER(p_id))) ORDER BY ROWNUM) LOOP
      htp.p('<tr><td>'||d.depth||'</td><td>'||
            LPAD('&nbsp;', (d.depth-1)*6, '&nbsp;')||esc(d.title)||'</td><td>'||d.status||
            '</td><td>'); prio_pill(d.priority);
      htp.p('</td><td>'||esc(d.owner)||'</td></tr>');
    END LOOP;
    htp.p('</table><p><a href="'||c_base||'todos">&larr; Back to todos</a></p>');
    page_foot;
  END subtasks;

  -- ---- categories admin (authorization enforced here) ---------------------
  PROCEDURE category_list(p_msg IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    IF v.is_admin <> 'Y' THEN                    -- UI-LAYER authorization
      page_head('Categories', v);
      htp.p('<div class="err">You need the Admin role to view Categories.</div>');
      page_foot; RETURN;
    END IF;
    page_head('Categories', v, p_msg);
    htp.p('<h1>Categories</h1>');
    htp.p('<table><tr><th>ID</th><th>Name</th><th>Description</th><th></th></tr>');
    FOR c IN (SELECT id, name, description FROM categories ORDER BY name) LOOP
      htp.p('<tr><td>'||c.id||'</td>');
      htp.p('<td><form class="inline" method="post" action="'||c_base||'category-save">'||
            '<input type="hidden" name="p_id" value="'||c.id||'">'||
            '<input name="p_name" value="'||esc(c.name)||'"></td>');
      htp.p('<td><input name="p_description" size="40" value="'||esc(c.description)||'">'||
            ' <button class="btn">Save</button></form></td>');
      htp.p('<td><form class="inline" method="post" action="'||c_base||'category-delete">'||
            '<input type="hidden" name="p_id" value="'||c.id||'">'||
            '<button class="btn warn">Delete</button></form></td></tr>');
    END LOOP;
    htp.p('</table>');
    htp.p('<h1 style="margin-top:20px">Add category</h1>');
    htp.p('<form method="post" action="'||c_base||'category-save">');
    htp.p('<p><label>Name</label><input name="p_name"></p>');
    htp.p('<p><label>Description</label><input name="p_description" size="40"></p>');
    htp.p('<p><label></label><button class="btn">Add</button></p></form>');
    page_foot;
  END category_list;

  PROCEDURE category_save(p_id IN VARCHAR2 DEFAULT NULL, p_name IN VARCHAR2 DEFAULT NULL,
                          p_description IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL OR v.is_admin <> 'Y' THEN go(c_base||'login'); RETURN; END IF;
    IF p_id IS NULL THEN
      INSERT INTO categories(id, name, description)
      VALUES (seq_categories.NEXTVAL, p_name, p_description);
    ELSE
      UPDATE categories SET name = p_name, description = p_description WHERE id = TO_NUMBER(p_id);
    END IF;
    COMMIT;
    go_msg('categories','Category saved.');
  EXCEPTION
    WHEN OTHERS THEN go_msg('categories', SQLERRM);
  END category_save;

  PROCEDURE category_delete(p_id IN VARCHAR2 DEFAULT NULL) IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL OR v.is_admin <> 'Y' THEN go(c_base||'login'); RETURN; END IF;
    DELETE FROM categories WHERE id = TO_NUMBER(p_id);
    COMMIT;
    go_msg('categories','Category deleted.');
  EXCEPTION
    WHEN OTHERS THEN go_msg('categories','Cannot delete (still in use?): '||SQLERRM);
  END category_delete;

  -- ---- audit log (admin) --------------------------------------------------
  PROCEDURE audit IS
    v t_ctx := ctx;
  BEGIN
    IF v.user_id IS NULL THEN go(c_base||'login'); RETURN; END IF;
    IF v.is_admin <> 'Y' THEN
      page_head('Audit', v);
      htp.p('<div class="err">You need the Admin role to view the Audit Log.</div>');
      page_foot; RETURN;
    END IF;
    page_head('Audit Log', v);
    htp.p('<h1>Audit Log (latest 100)</h1>');
    htp.p('<table><tr><th>When</th><th>Todo</th><th>Action</th><th>Column</th>'||
          '<th>Old</th><th>New</th><th>By</th></tr>');
    FOR a IN (
      SELECT * FROM (
        SELECT changed_at, todo_id, action, column_name, old_value, new_value, changed_by
          FROM todo_audit ORDER BY id DESC
      ) WHERE ROWNUM <= 100
    ) LOOP
      htp.p('<tr><td>'||TO_CHAR(a.changed_at,'YYYY-MM-DD HH24:MI')||'</td><td>'||a.todo_id||
            '</td><td>'||a.action||'</td><td>'||esc(a.column_name)||'</td><td>'||
            esc(a.old_value)||'</td><td>'||esc(a.new_value)||'</td><td>'||esc(a.changed_by)||'</td></tr>');
    END LOOP;
    htp.p('</table>');
    page_foot;
  END audit;

END TODO_WEB;
/
SHOW ERRORS PACKAGE TODO_WEB
SHOW ERRORS PACKAGE BODY TODO_WEB

-- ----------------------------------------------------------------------------
-- ORDS wiring: REST-enable the schema and map URLs -> TODO_WEB procedures.
-- (Legacy "PL/SQL gateway" style, implemented with ORDS resource modules.)
-- ----------------------------------------------------------------------------
DECLARE
  PROCEDURE h(p_pattern IN VARCHAR2, p_method IN VARCHAR2, p_call IN VARCHAR2) IS
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'todo.ui', p_pattern => p_pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'todo.ui', p_pattern => p_pattern, p_method => p_method,
      p_source_type => ORDS.source_type_plsql, p_source => p_call);
  END h;
BEGIN
  -- Fresh start for the module (clears the test handlers too).
  BEGIN ORDS.DELETE_MODULE(p_module_name => 'todo.ui'); EXCEPTION WHEN OTHERS THEN NULL; END;

  ORDS.ENABLE_SCHEMA(
    p_enabled => TRUE, p_schema => 'TODO_APP',
    p_url_mapping_type => 'BASE_PATH', p_url_mapping_pattern => 'todo',
    p_auto_rest_auth => FALSE);

  ORDS.DEFINE_MODULE(p_module_name => 'todo.ui', p_base_path => '/ui/');

  h('login',           'GET',  'BEGIN todo_web.login(:p_msg); END;');
  h('do-login',        'POST', 'BEGIN todo_web.do_login(:p_username, :p_password); END;');
  h('logout',          'GET',  'BEGIN todo_web.logout; END;');
  h('home',            'GET',  'BEGIN todo_web.home; END;');
  h('todos',           'GET',  'BEGIN todo_web.list_todos(:p_status, :p_category, :p_priority, :p_overdue, :p_msg); END;');
  h('todo',            'GET',  'BEGIN todo_web.todo_form(:p_id); END;');
  h('save',            'POST', 'BEGIN todo_web.save(:p_id, :p_title, :p_category_id, :p_parent_id, :p_priority, :p_status, :p_due_date, :p_description); END;');
  h('complete',        'POST', 'BEGIN todo_web.complete(:p_id); END;');
  h('cancel',          'POST', 'BEGIN todo_web.cancel(:p_id); END;');
  h('subtasks',        'GET',  'BEGIN todo_web.subtasks(:p_id); END;');
  h('categories',      'GET',  'BEGIN todo_web.category_list(:p_msg); END;');
  h('category-save',   'POST', 'BEGIN todo_web.category_save(:p_id, :p_name, :p_description); END;');
  h('category-delete', 'POST', 'BEGIN todo_web.category_delete(:p_id); END;');
  h('audit',           'GET',  'BEGIN todo_web.audit; END;');

  COMMIT;
END;
/

PROMPT
PROMPT Web UI installed. Open:  http://localhost:8181/ords/todo/ui/home
PROMPT
