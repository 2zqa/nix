{ pkgs }:

pkgs.writeShellApplication {
  name = "update-author";

  runtimeInputs = with pkgs; [
    git
    git-filter-repo
  ];

  text = ''
    fail() {
      echo "update-author: $*" >&2
      exit 1
    }

    new_name="$(git config user.name || true)"
    new_email="$(git config user.email || true)"
    [ -n "$new_name" ] && [ -n "$new_email" ] || fail "git config user.name/user.email is not set"

    [ ! -e .mailmap ] || fail ".mailmap exists; remove it first"

    re='^[[:space:]]*[0-9]+[[:space:]]+(.*)[[:space:]]<(.*)>$'
    read_authors() {
      local out line
      out="$(git shortlog --summary --email --all)"
      cur_names=()
      cur_emails=()
      while IFS= read -r line; do
        [[ $line =~ $re ]] || continue
        cur_names+=("''${BASH_REMATCH[1]}")
        cur_emails+=("''${BASH_REMATCH[2]}")
      done <<<"$out"
    }

    read_authors
    old_names=()
    old_emails=()
    emails=()
    declare -A seen
    for i in "''${!cur_names[@]}"; do
      name="''${cur_names[i]}"
      email="''${cur_emails[i]}"
      if [ "$name" = "$new_name" ] && [ "$email" = "$new_email" ]; then
        continue
      fi
      old_names+=("$name")
      old_emails+=("$email")
      if [ -z "''${seen[$email]:-}" ]; then
        seen[$email]=1
        emails+=("$email")
      fi
    done

    [ "''${#emails[@]}" -gt 0 ] || fail "nothing to update"

    if [ "''${#emails[@]}" -eq 1 ]; then
      target="''${emails[0]}"
    else
      [ -t 0 ] || fail "multiple emails in history; run interactively to pick one"
      options=()
      for e in "''${emails[@]}"; do
        names=""
        for i in "''${!old_emails[@]}"; do
          if [ "''${old_emails[i]}" = "$e" ]; then
            names+="''${names:+, }''${old_names[i]}"
          fi
        done
        options+=("$e ($names)")
      done
      PS3="Replace which email? "
      target=""
      select opt in "''${options[@]}"; do
        if [ -n "$opt" ]; then
          target="''${emails[$((10#$REPLY - 1))]}"
          break
        fi
      done
      [ -n "$target" ] || fail "no email selected"
    fi

    # filter-repo removes the remotes, so remember the URL for the hint.
    origin_url="$(git remote get-url origin 2>/dev/null || echo '<url-to-origin>')"

    # New Name <new@x> Old Name <old@x>
    mailmap() {
      for i in "''${!old_emails[@]}"; do
        if [ "''${old_emails[i]}" = "$target" ]; then
          printf '%s <%s> %s <%s>\n' "$new_name" "$new_email" "''${old_names[i]}" "$target"
        fi
      done
    }

    # Old Name==>New Name, old@x==>new@x
    replacements() {
      for i in "''${!old_emails[@]}"; do
        if [ "''${old_emails[i]}" = "$target" ] && [ "''${old_names[i]}" != "$new_name" ]; then
          printf '%s==>%s\n' "''${old_names[i]}" "$new_name"
        fi
      done
      if [ "$target" != "$new_email" ]; then
        printf '%s==>%s\n' "$target" "$new_email"
      fi
    }

    if ! output="$(git filter-repo --force --mailmap <(mailmap) --replace-text <(replacements) 2>&1)"; then
      echo "$output" >&2
      fail "git filter-repo failed"
    fi

    read_authors
    for i in "''${!cur_names[@]}"; do
      for j in "''${!old_names[@]}"; do
        if [ "''${cur_names[i]}" = "''${old_names[j]}" ] && [ "''${cur_emails[i]}" = "''${old_emails[j]}" ] \
          && [ "''${old_emails[j]}" = "$target" ]; then
          fail "verification failed: '$(printf '%s <%s>' "''${cur_names[i]}" "''${cur_emails[i]}")' is still in the history"
        fi
      done
    done

    echo "Authors now:"
    git shortlog --summary --email --all
    echo
    echo "Next steps:"
    echo "git remote add origin $origin_url"
    echo "git push --all --force"
  '';
}
