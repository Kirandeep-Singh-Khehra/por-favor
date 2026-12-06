package main

import (
    "fmt"
    "os"
    "path/filepath"
    "runtime/debug"

    "github.com/Kirandeep-Singh-Khehra/por-favor/internal/policy"
    "golang.org/x/sys/unix"
)

type Cmd struct {
    Path string
    Args []string
    Envp []string
}

func lookPathTrusted(name string) (string, error) {
    paths := []string{
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
    }

    for _, dir := range paths {
        p := filepath.Join(dir, name)

        info, err := os.Stat(p)
        if err != nil {
            continue
        }

        if !info.IsDir() && info.Mode()&0111 != 0 {
            return p, nil
        }
    }

    return "", fmt.Errorf("%s not found", name)
}

func main() {
    debug.SetTraceback("all")
    escalationGranted := false

    ruid := os.Getuid()
    rgid := os.Getgid()
    euid := os.Geteuid()
    egid := os.Getegid()

    identity := policy.ProcessIdentity{
        Real: policy.Identity{
            UID: ruid,
            GID: rgid,
        },
        Effective: policy.Identity{
            UID: euid,
            GID: egid,
        },
    }

    var cmd Cmd

    policyPath := "/var/lib/porfavor-policy.star"
    p, err := policy.Load(policyPath, identity)
    if err != nil {
        fmt.Fprintf(os.Stderr, "por-favor: %v\n", err)
        os.Exit(1)
    }

    if filepath.Base(os.Args[0]) == "por-favor" {
        if len(os.Args) <= 1 {
            fmt.Fprintf(os.Stderr, "por-favor: needs args or symlink it to a binary")
            os.Exit(1)
        }
        cmd.Args = os.Args[1:]
    } else {
        cmd.Args = os.Args[0:]
    }

    escalationGranted, validatedPath, env, err := p.Validate(
        filepath.Base(cmd.Args[0]),
        cmd.Args,
    )

    if err != nil {
        fmt.Fprintf(os.Stderr, "por-favor: %v\n", err)
        os.Exit(1)
    }

    if escalationGranted {
        if err := unix.Setresgid(egid, egid, egid); err != nil {
            fmt.Fprintf(os.Stderr, "setresgid: %v\n", err)
            os.Exit(1)
        }

        if err := unix.Setresuid(euid, euid, euid); err != nil {
            fmt.Fprintf(os.Stderr, "setresuid: %v\n", err)
            os.Exit(1)
        }

        if validatedPath[0] == '/' {
            cmd.Path = validatedPath
        } else {
            trustedValidatedPath, err := lookPathTrusted(validatedPath)
            if err != nil {
                fmt.Fprintf(os.Stderr, "por-favor: %v\n", err)
                os.Exit(1)
            }
            cmd.Path = trustedValidatedPath
        }

        cmd.Envp = env
    } else {
        if err := unix.Setresgid(rgid, rgid, rgid); err != nil {
            fmt.Fprintf(os.Stderr, "setresgid: %v\n", err)
            os.Exit(1)
        }

        if err := unix.Setresuid(ruid, ruid, ruid); err != nil {
            fmt.Fprintf(os.Stderr, "setresuid: %v\n", err)
            os.Exit(1)
        }

        trustedPath, err := lookPathTrusted(filepath.Base(cmd.Args[0]))
        if err != nil {
            fmt.Fprintf(os.Stderr, "por-favor: %v\n", err)
            os.Exit(1)
        }

        cmd.Path = trustedPath
        cmd.Envp = os.Environ()
    }

    if err := unix.Exec(cmd.Path, cmd.Args, cmd.Envp); err != nil {
        fmt.Fprintf(os.Stderr, "exec: %v\n", err)
        os.Exit(1)
    }
}
