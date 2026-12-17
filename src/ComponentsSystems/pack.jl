"""
Pack blueprints together into a struct of this type into a rigid, semantic structure
that makes it possible to name-access the contained blueprints
and comfortably edit them.
Not much is checked yet: the user is responsible for ensuring that:

  - all fields and sub-fields are blueprints.
  - all provided blueprints are compatible together.
  - they are meaningful together (otherwise just resort to `System(...)` or `+`).
"""
abstract type BlueprintPack end

#-------------------------------------------------------------------------------------------
"Recurse into all contained blueprints, including those in sub-packs."
blueprints(pk::BlueprintPack) =
    I.map(fieldnames(typeof(pk))) do fn
        bp = getfield(pk, fn)
        bp isa BlueprintPack ? blueprints(bp) : (bp,)
    end |> I.flatten

#-------------------------------------------------------------------------------------------
macro construct_by_fields(T, fields)
    Expr(:splatnew, T, fields) |> esc # TODO: Undocumented julia internals? Workaround?
end

"Default-construct by matching field names to blueprint constructors."
function (::Type{PK})(args...; kwargs...) where PK<:BlueprintPack
    isempty(args) || argerr("Only keywords arguments are accepted for packed blueprints.")
    exp = fieldnames(PK)
    act = keys(kwargs)
    more = setdiff(act, exp)
    miss = setdiff(exp, act)
    if !isempty(more)
        jg(l, last) = join_elided(l, ", ", " $last "; coleach = green)
        s = length(more) == 1 ? "" : "s"
        argerr("Unexpected input$s: $(jg(more, "and")).\n\
                Did you mean: $(jg(miss, "or"))?")
    end
    fields = []
    for (fn, BP) in zip(fieldnames(PK), fieldtypes(PK))
        input = if haskey(kwargs, fn)
            kwargs[fn]
        else
            default(PK, Val(fn))
        end
        input === NoDefault &&
            argerr("No input provided for $green$fn$reset and no default value.")
        a, k = to_args_kwargs(input)
        built = BP(a...; k...)
        push!(fields, built)
    end
    @construct_by_fields(PK, Tuple(fields))
end

"Extend to get default value for the given field."
default(::Type{<:BlueprintPack}, ::Val) = NoDefault
struct NoDefault end

# Interpret raw input value as arguments to pass to another function.
to_args_kwargs(input) = ((input,), (;))
to_args_kwargs(input::Tuple) = (input, (;))
to_args_kwargs(input::NamedTuple) = ((), input)
to_args_kwargs(input::Tuple{<:Any,NamedTuple}) = ((input[1],), input[2])
to_args_kwargs(input::Tuple{Tuple,NamedTuple}) = input
to_args_kwargs(args...; kwargs...) = (args, kwargs)

#-------------------------------------------------------------------------------------------
"Recursive display of blueprints shortlines."
function packdisplay(io::IO, pk::BlueprintPack; level = 0)
    PK = typeof(pk)
    print(io, "$yellow$PK$reset:")
    for fn in fieldnames(PK)
        bp = getfield(pk, fn)
        print(io, "\n" * "  " ^ (level + 1) * ".$green$fn$reset: ")
        if bp isa BlueprintPack
            packdisplay(io, bp; level = level + 1)
            continue
        end
        display_short(io, bp; color = true)
    end
end

Base.show(io::IO, pk::BlueprintPack) = packdisplay(io, pk)
