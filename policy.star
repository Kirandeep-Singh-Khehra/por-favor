# POR-FAVOR POLICY
# Ask your admin if you want to change the policy.

# GLOBALS SET are:
# print("real uid:", PROCESS.real.uid)
# print("real gid:", PROCESS.real.gid)
# print("effective uid:", PROCESS.effective.uid)
# print("effective gid:", PROCESS.effective.gid)

COMMON_ENV = [
    "HOME=/var/lib/por-favor",
    "PATH=/usr/local/bin:/usr/bin:/bin",
    "LANG=C",
]

DOCKER_ENV = COMMON_ENV + [
    "DOCKER_HOST=unix:///run/user/{}/docker.sock".format(
        PROCESS.real.uid
    ),
]

def validate(cmd, args, env):
    if cmd == "gitx":
        granted = (
            len(args) >= 3 and
            len(args) <= 4 and
            args[1] in ["clone", "pull", "push", "fetch"] and
            not args[2].startswith("-") and
            (len(args) == 3 or not args[3].startswith("-"))
        )
        return granted, "echo", COMMON_ENV

    elif cmd == "ssh":
        granted = (
            len(args) == 5 and
            args[1] == "-o" and
            args[2] == "SendEnv=GIT_PROTOCOL" and
            args[3] in [
                "git@gitlab.mycompany.com",
                "git@github.com",
            ] and
            (
                args[4].startswith("git-receive-pack 'username/") or
                args[4].startswith("git-upload-pack 'username/")
            )
        )
        return granted, cmd, COMMON_ENV

    elif cmd == "docker":
        granted = (
            len(args) == 3 and
            args[1] == "pull" and
            not args[2].startswith("-")
        )
        return granted, cmd, DOCKER_ENV

    elif cmd in ["some"]: # Example of wrapper usage
        return True, "/var/lib/por-favor/bin/" + cmd + "-wrap.sh", COMMON_ENV + [
            "user={}".format(PROCESS.real.uid)
        ]

    return False, "", []
