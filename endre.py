def bytt(sti, gammelt, nytt):
    s = open(sti, encoding="utf-8", newline="").read()
    assert s.count(gammelt) == 1, (sti, gammelt[:60])
    open(sti, "w", encoding="utf-8", newline="").write(s.replace(gammelt, nytt))
p = ".github/scripts/planlagt-claude.py"
bytt(p, '        grunner, anon = feilmeldinger_trengs()\n        if not grunner and not anon:\n',
        '        # BIT=prove: kjører hele kjeden (forbered, døra, lagre) uten å starte Claude, så den koster ingenting\n'
        '        grunner, anon = ([], 0) if BIT == "prove" else feilmeldinger_trengs()\n'
        '        if not grunner and not anon and BIT != "prove":\n')
