"Expand into a graph-level scalar given the value."
abstract type GraphScalarBlueprint <: Blueprint end

"""
Typical setup for a component bringing a new graph-level scalar data to the network.
The data is passed as-is to the internals, so it is enforced to be immutable.
Returns the defined component and its type.
"""
function define_graph_field(mod::Module, s::SL.GraphField;
    componentname = SL.CamelCase(s),
    raw_from = "raw $(SL.snake_case(s)) value", # (`nothing` for marker field with no data)
    requires = [],
)
    S = typeof(s)
    shortname, singular, Singular = SL.name_variants(s)

    # ======================================================================================
    # Only one blueprint for now.

    # Prepare dedicated blueprints module and populate namespace.
    Blueprints = Symbol(Singular, :Blueprints)
    field = shortname
    bpmod = mod.eval(
        (
            quote
                module $Blueprints
                import EcologicalNetworksDynamics.Interface: IT, @bp_construct
                const s = $s
                end
            end
        ).args |> last,
    )

    if isnothing(raw_from)
        bpmod.eval(quote
            struct Raw <: IT.GraphScalarBlueprint end
            export Raw
            IT.register_blueprint(Raw, "no particular data (marker component)"; s)
        end)
    else
        T = SL.type(s)
        ST.is_deep_immutable(T) || throw(
            "Cannot pick this type for graph-level scalar data because it is mutable: $T.",
        )
        bpmod.eval(quote
            const T = $T
            mutable struct Raw <: IT.GraphScalarBlueprint
                $field::T
                @bp_construct Raw
            end
            export Raw
            IT.register_blueprint(Raw, $raw_from; s)
        end)
    end

    # ======================================================================================
    # The component itself.

    CPname = componentname |> Meta.quot
    cp = IT.eval(
        quote # Need to reach toplevel first to access generated values.
            define_component($CPname, $mod;
                blueprints = [$bpmod],
                requires = $requires,
            )
        end,
    )
    CP = typeof(cp)
    IT.eval(
        quote
            SL.component(::$S) = $cp
            (::$CP)(args...; kwargs...) = $cp.Raw(args...; kwargs...)
            CS.shortline(io::IO, md::Model, ::$CP) = graph_scalar_shortline($s, io, md)
        end,
    )

    # ======================================================================================
    # Queries.

    Methods = Symbol(Singular, :Methods)
    props = [SL.fieldname(s), shortname]
    mod.eval(
        (
            quote
                module $Methods
                using EcologicalNetworksDynamics.Interface:
                    IT, SL, Network, Model
                const s, CP, props = $s, $CP, $props
                get_value(::Network, md::Model) = IT.get_value(md, s)
                IT.define_method(get_value; read_as = props, depends = [CP])
                if !SL.readonly(s)
                    set_value!(::Network, md::Model, input) =
                        IT.mut_set!(md, s, IT.wholedata, input)
                    IT.define_method(set_value!; write_as = props, depends = [CP])
                end
                end
            end
        ).args |> last,
    )

    (cp, CP)

end

# ==========================================================================================
# Specialisation for this typical component type.
# The data may be aliased throughout the default lowering pipeline,
# because it has been checked for immutability anyway.

function expand!(md::Model, s::SL.GraphField, low)
    nw, f = ST.network(md), SL.fieldname(s)
    ST.add_field!(nw, f, low)
end

function get_value(md::Model, s::SL.GraphField)
    entry = ST.entry(md, s)
    ST.read(entry) do value
        value # Just leak it: immutable.
    end
end

function mutate!(md::Model, s::SL.GraphField, ::WholeData, low)
    entry = ST.entry(md, s)
    ST.reassign!(entry, low)
end

#-------------------------------------------------------------------------------------------
# Display.

function graph_scalar_shortline(s::SL.GraphField, io, md::Model)
    fc = CS.field_color
    entry = ST.entry(md, s)
    cp = SL.component(s)
    CS.compdisplay(io, cp)
    read(entry) do value
        print(io, ": $fc$(repr(value))$reset")
    end
end
