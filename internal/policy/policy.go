package policy

import (
    "fmt"
    "os"
    "strings"

    "go.starlark.net/starlark"
    "go.starlark.net/starlarkstruct"
    "go.starlark.net/syntax"
)

type Policy struct {
    thread   *starlark.Thread
    validate starlark.Value
}

type Identity struct {
    UID int
    GID int
}

type ProcessIdentity struct {
    Real      Identity
    Effective Identity
}

func identityValue(id Identity) starlark.Value {
    return starlarkstruct.FromStringDict(
        starlark.String("identity"),
        starlark.StringDict{
            "uid": starlark.MakeInt(id.UID),
            "gid": starlark.MakeInt(id.GID),
        },
    )
}

func processIdentityValue(id ProcessIdentity) starlark.Value {
    return starlarkstruct.FromStringDict(
        starlark.String("process"),
        starlark.StringDict{
            "real":      identityValue(id.Real),
            "effective": identityValue(id.Effective),
        },
    )
}

func Load(filename string, identity ProcessIdentity) (*Policy, error) {
    thread := &starlark.Thread{
        Name: "por-favor-policy",
    }

    predeclared := starlark.StringDict{
        "PROCESS": processIdentityValue(identity),
    }

    globals, err := starlark.ExecFileOptions(
        &syntax.FileOptions{},
        thread,
        filename,
        nil,
        predeclared,
    )
    if err != nil {
        return nil, fmt.Errorf("load policy: %w", err)
    }

    validate, ok := globals["validate"]
    if !ok {
        return nil, fmt.Errorf("policy does not define validate()")
    }

    if _, ok := validate.(*starlark.Function); !ok {
        return nil, fmt.Errorf("policy validate is not a function")
    }

    return &Policy{
        thread:   thread,
        validate: validate,
    }, nil
}

func (p *Policy) Validate(cmd string, args []string) (bool, string, []string, error) {
    starArgs := make([]starlark.Value, len(args))

    for i, arg := range args {
        starArgs[i] = starlark.String(arg)
    }

    starEnvDict := starlark.NewDict(0)
    for _, env := range os.Environ() {
        parts := strings.SplitN(env, "=", 2)

        key := parts[0]
        value := ""

        if len(parts) == 2 {
            value = parts[1]
        }

        if err := starEnvDict.SetKey(
            starlark.String(key),
            starlark.String(value),
        ); err != nil {
            return false, "", nil, err
        }
    }

    result, err := starlark.Call(
        p.thread,
        p.validate,
        starlark.Tuple{
            starlark.String(cmd),
            starlark.NewList(starArgs),
            starEnvDict,
        },
        nil,
    )
    if err != nil {
        return false, "", nil, fmt.Errorf("policy validation: %w", err)
    }

    ret, ok := result.(starlark.Tuple)
    if !ok || len(ret) != 3 {
        return false, "", nil, fmt.Errorf(
            "validate() must return (bool, list)",
        )
    }

    granted, ok := ret[0].(starlark.Bool)
    if !ok {
        return false, "", nil, fmt.Errorf(
            "validate() first return value must be bool, got %s",
            ret[0].Type(),
        )
    }

    path, ok := ret[1].(starlark.String)
    if !ok {
        return false, "", nil, fmt.Errorf(
            "validate() second return value must be string, got %s",
            ret[0].Type(),
        )
    }

    envList, ok := ret[2].(*starlark.List)
    if !ok {
        return false, "", nil, fmt.Errorf(
            "validate() third return value must be list, got %s",
            ret[1].Type(),
        )
    }

    env := make([]string, envList.Len())

    for i := 0; i < envList.Len(); i++ {
        v := envList.Index(i)

        s, ok := v.(starlark.String)
        if !ok {
            return false, "", nil, fmt.Errorf(
                "env[%d] must be string, got %s",
                i,
                v.Type(),
            )
        }

        env[i] = string(s)
    }

    return bool(granted), string(path), env, nil
}
