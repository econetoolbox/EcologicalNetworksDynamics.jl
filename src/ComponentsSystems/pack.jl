"""
Pack blueprints together into a struct of this type into a rigid, semantic structure
that makes it possible to name-access the contained blueprints
and comfortably edit them.
Fields are either `BlueprintPack` themselves
or blueprints of any type provided all variants of one field
bring the same component and no other component.
Provides convenience editing interface using `setproperty!`.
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
"Define a blueprint pack type given field names and component types."
function define_blueprint_pack(mod::Module, Name::Symbol; fields...)
    str = quote
        mutable struct $Name <: $BlueprintPack end
        $Name
    end
    gen = str.args[2].args[3].args # Struct fields.
    map = Dict{Symbol,Union{CompRef,Type{<:BlueprintPack}}}()
    for (name, CP) in pairs(fields)
        field = if CP isa Type && CP <: BlueprintPack
            quote
                $name::$BlueprintPack
            end
        else
            CP isa CompRef || argerr("Not a component: $CP.")
            quote
                $name::$Blueprint # Constrained to bring exactly and only this component.
            end
        end
        map[name] = CP
        push!(gen, field)
    end
    PK = mod.eval(str)
    for (name, CP) in map
        name = Meta.quot(name)
        eval(quote
            constructor(::Type{$PK}, ::Val{$name}) = $CP
        end)
    end
    PK
end
"Either the component brought by this field, its type, or `BlueprintPack` to mark sub-pack."
constructor(pk::BlueprintPack, args...; kwargs...) =
    constructor(typeof(pk), args...; kwargs...)

Base.:(==)(a::BlueprintPack, b::BlueprintPack) = EN.fieldwise_eq(a, b)

#-------------------------------------------------------------------------------------------
macro construct_by_fields(T, fields)
    Expr(:splatnew, T, fields) |> esc # TODO: Undocumented julia internals? Workaround?
end

"Default-construct by matching field names to component constructors."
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
    for name in fieldnames(PK)
        # Extract relevant input.
        input = if haskey(kwargs, name)
            kwargs[name]
        else
            default(PK, Val(name))
        end
        input === NoDefault &&
            argerr("No input provided for $green$name$reset and no default value.")
        built = construct_field(PK, name, input)
        push!(fields, built)
    end
    @construct_by_fields(PK, Tuple(fields))
end

"Construct field value from input, unless already of the right type."
function construct_field(PK::Type{<:BlueprintPack}, name::Symbol, input)
    Target = fieldtype(PK, name)
    Cst = constructor(PK, Val(name)) # The associated constructor.
    function check_brought_component(built)
        exp = component_type.([Cst])
        act = component_type.(componentsof(built))
        exp == act
    end
    if input isa Blueprint && check_brought_component(input)
        input
    else
        a, k = to_args_kwargs(input)
        built = Cst(a...; k...)
        if Cst isa CompRef
            built isa Blueprint ||
                argerr("Constructor did not yield a $name::Blueprint: bug in the lib.\n\
                       $(rept(built))")
            check_brought_component(built) ||
                argerr("Constructor did not yield a $name::Blueprint for (only) $Cst: \
                        bug in the lib.\n$(rept(built))")
        else
            built isa Target ||
                throw("Constructor did not yield a $name::$Target: bug in the lib.")
        end
        built
    end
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
# Edit using property name access.

function Base.setproperty!(pk::BlueprintPack, name::Symbol, input)
    CP = constructor(pk, Val(name))
    isnothing(CP) && setfield!(pk, name, input)
    built = construct_field(typeof(pk), name, input)
    setfield!(pk, name, built)
end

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
Base.show(io::IO, ::MIME"text/plain", pk::BlueprintPack) = packdisplay(io, pk)

"Recursive display of components expected to be brought by the blueprints."
function packdisplay(io::IO, ::Type{PK}; level = 0) where {PK<:BlueprintPack}
    print(io, "$yellow$PK$reset:")
    for fn in fieldnames(PK)
        cst = constructor(PK, Val(fn))
        print(io, "\n" * "  " ^ (level + 1) * ".$green$fn$reset: ")
        if cst isa Type && cst <: BlueprintPack
            packdisplay(io, cst; level = level + 1)
            continue
        end
        compdisplay(io, cst; color = true)
    end
end
Base.show(io::IO, ::MIME"text/plain", PK::Type{<:BlueprintPack}) = packdisplay(io, PK)
