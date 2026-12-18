"Parent of components bringing NTI topology layer."
abstract type LayerTopology <: Component end

"""
Blueprints expanding into a random NTI topology according to the relevant model
with the given desired number of links `L` or connectance `C`.
Careful that this random expansion yields possible
`model + blueprint != same_model + same_blueprint`.
"""
abstract type RandomTopology <: Blueprint end

"Selector to the potential web underlying the user-defined web."
function potential end

"""
Construct default web selector + associated `potential_`.
This unfortunately has to be extracted from the next
because julia needs to reach toplevel between the two.
"""
function define_web_selectors(webname::Symbol)
    s, S = SL.Web(webname)
    w = SL.webname(s)
    p, P = SL.Web(Symbol(:potential_, w))
    SL.eval(
        quote
            is_sparse(::$S) = true
            name_variants(::$P) = Symbol.((:potential_, :Potential), name_variants($s))
            component(::$P) = EN.Foodweb
            sidenames(::$P) = (:species, :species)
            is_sparse(::$P) = true
            (::typeof($potential))(::$S) = $p
        end,
    )
    (s, S), (p, P)
end

"""
Typical setup for a collection of components and blueprints
bringing a new non-trophic layer to the network.
"""
function define_typical_nti(
    mod::Module,
    s::SL.Web,
    potential_links::Function,
    short::Symbol,
)
    p = potential(s)

    # Lazily construct potential web on first property access.
    decorator(fn) = function decorated(nw::Network, md::Model)
        wp = SL.webname(p)
        if !haskey(nw.webs, wp)
            n = md.species.count
            A = spzeros(Bool, (n, n))
            for (i, j) in potential_links(nw, md)
                A[i, j] = true
            end
            tp = ST.SparseReflexive(A)
            ST.add_web!(nw, SL.webname(p), SL.sidenames(p), tp)
        end
        fn(nw, md)
    end
    IT.define_web_properties(mod, p;
        depends = [EN.Foodweb],
        decorator,
    )

    bps = mod.eval(
        (
            quote
                module Blueprints
                using EcologicalNetworksDynamics.Interface:
                    IT, SL, CS, Blueprint, Option, @bp_construct
                const s = $s
                mutable struct Random <: $RandomTopology
                    L::Option{Int64}   # Conceptually a..
                    C::Option{Float64} # .. runtime-checked enum.
                    # Can only configure symmetry if the underlying potential is.
                    $(SL.is_symmetric(p) ? :(symmetry::Bool) : nothing)
                    @bp_construct Random
                end
                IT.register_blueprint(Random, "random model"; s)
                export Random
                end
            end
        ).args |> last,
    )
    exbp(bpname::Symbol) = bps.eval(bpname) # (required to reach toplevel again)

    #---------------------------------------------------------------------------------------

    # The actual topology component brings effective links to the model.
    Topology, _Topology = IT.define_reflexive_web_component(mod, s;
        componentname = :Topology,
        requires = [EN.Foodweb],
        blueprints = [exbp(:Random)],
        super = LayerTopology,
    )

    # Extra indirection required to perform further late-checking.
    for BP in [Topology.Matrix, Topology.Adjacency]
        IT.eval(
            quote
                bp_late_check(md::Model, BP::$BP, data) =
                    $Nti.nti_late_check(md::Model, BP, data)
            end,
        )
    end

    #---------------------------------------------------------------------------------------
    # The intensity component (and its default blueprints) bring values to the edges.

    wb = SL.webname(s)
    i, I = SL.EdgeField(wb, :intensity)
    w, W = SL.name_variants(s)
    IT.eval(
        quote
            SL.name_variants(::$I) = $(Symbol.(
                (w, w, W, W, short),
                (:_intensity, :_intensities, :Intensity, :Intensities, Symbol()),
            ))
            SL.type(::$I) = Float64
            IT.early_check(::$I, x::Real) = IT.non_negative(Float64, x)
        end,
    )

    # Need to evaluate at toplevel to benefit from prior definitions withn this fn body.
    Intensity, _Intensity = IT.eval(quote
        define_web_field_component($mod, $i; componentname = :Intensity)
    end)

    #---------------------------------------------------------------------------------------
    # The functional form component bring a single graph-level data.

    f, F = SL.GraphField(Symbol(wb, :_functional_form))
    IT.eval(
        quote
            SL.name_variants(::$F) =
                $(:fn, Symbol(w, :_functional_form), Symbol(W, :FunctionalForm))
            SL.type(::$F) = Function
            IT.early_check(::$F, fn) = IT.callable(fn, Float64, Float64)
        end,
    )
    FunctionalForm, _FunctionalForm = IT.eval(
        quote
            define_graph_field($mod, $f; componentname = :FunctionalForm,
                raw_from = "function($($("$short")), d$($("$short"))) -> effect",
            )
        end,
    )

    #---------------------------------------------------------------------------------------
    # The overall 'Layer' component brings them all and is used to mean them all.
    # This is a simple "marker" component with no actual data associated with it.
    # Its mere *presence* indicates that all other components are ready.

    l, L = SL.GraphField(Symbol(wb, :_layer))
    IT.eval(quote
        SL.name_variants(::$L) = $(Symbol(), Symbol(w, :_layer), Symbol(W, :Layer))
    end)

    Layer, _Layer = IT.eval(
        quote
            define_graph_field($mod, $l;
                componentname = :Layer,
                raw_from = nothing,
                requires = $[Topology, Intensity, FunctionalForm],
            )
        end,
    )

    # It has a blueprint that brings them all anyway.
    Pack = CS.define_blueprint_pack(mod, :Pack;
        topology = Topology,
        intensity = Intensity,
        functional_form = FunctionalForm,
        layer = Layer,
    )

    CS.eval(
        quote
            default(::Type{$Pack}, ::Val{:intensity}) = $mod.default.intensity
            default(::Type{$Pack}, ::Val{:functional_form}) = $mod.default.functional_form
            default(::Type{$Pack}, ::Val{:layer}) = ()
        end,
    )

end

# ==========================================================================================
# Construct.

function IT.construct(s::SL.Web, cp::LayerTopology, args...; kwargs...)
    isempty(kwargs) || return cp.Random(args...; kwargs...)
    isempty(args) && argerr("No argument provided.")
    input, rest... = args
    invoke(IT.construct, Tuple{SL.Web,Component,Any,Vararg},
        s, cp, input, rest...; kwargs...)
end

function IT.construct(BP::Type{<:RandomTopology}, args...; kwargs...)
    s = IT.selector(BP)
    try
        Nti.parse_random_links_arguments(s, kwargs)
    catch e
        e isa Mx.Use2DErr || rethrow(e)
        checkerr(e.mess, rethrow)
    end
end

function parse_random_links_arguments(s::SL.Web, kwargs)
    p = potential(s)
    sp = SL.is_symmetric(p)
    w = SL.webname(s)
    args = Mx.parse_multiplex_parameter_for_interaction(w, kwargs;
        check = check_parsed_random_links_arguments)
    args = MultiplexParametersDict{Any}(args)
    L = pop!(args, :L, nothing)
    C = pop!(args, :C, nothing)
    sym = sp ? pop!(args, :s, multiplex_defaults[:s][w]) : nothing
    isnothing(C) || urefguard(:C) do
        IT.fraction(Float64, C)
    end
    isnothing(L) || urefguard(:L) do
        IT.non_negative(Int, L)
        sp && sym && L % 2 != 0 &&
            checkerr(L,
                "The desired number of links in a symmetric context should be even.")
    end
    sp ? (L, C, sym) : (L, C)
end

function check_parsed_random_links_arguments(args, int, _)
    isnothing(int) && throw("BUG: should only be called in explicit interaction context.")
    args = args[int]
    given(p) = haskey(args, p)
    if given(:L) && given(:C)
        (Larg, L) = args[:L]
        (Carg, C) = args[:C]
        # XXX: could we not just `checkerr`?
        Mx.u2derr("Cannot specify both connectance and number of links \
                   for drawing random links.\n\
                   Received both $(Mx.expand(Larg)) ($L) and $(Mx.expand(Carg)) ($C).")
    end
    if !(given(:L) || given(:C))
        c = col(cyan)
        C, L = c.(("C", "L"))
        Mx.u2derr("Neither connectance ($C) or number of links ($L) \
                   has been specified for drawing random links.")
    end
end

#-------------------------------------------------------------------------------------------
# Early check.

function IT.bp_early_check(bp::RandomTopology)
    s = IT.selector(bp)
    BP = typeof(bp)
    names = fieldnames(BP)
    fields = NamedTuple{names}(getfield.((bp,), names))
    try
        parse_random_links_arguments(s, pairs(filter(!isnothing, fields)))
    catch e
        e isa Mx.Use2DErr || rethrow(e)
        checkerr(e.mess, rethrow)
    end
end

#-------------------------------------------------------------------------------------------
# Late check: in addition to typical checks, need to verify links against potential links.

function nti_late_check(md::Model, bp::Blueprint, data)
    s = IT.selector(bp)
    IT.late_check(md, s, data) # Generic checks first.
    check_against_potential(md, bp, data)
end

function check_against_potential(md, bp, data)
    w = IT.selector(bp) |> SL.webname
    mask = potential_interaction(md, bp).mask
    for (i, j) in iter_edges(data)
        mask[i, j] && continue
        y = col(yellow)
        checkerr(
            true,
            "Not a potential $(y(w)) link.";
            mref = to_mref((i, j), md, first(SL.Web(:trophic))),
        )
    end
    data
end
iter_edges(adj::IT.BinAdjacency) = IT.iter(adj)
iter_edges(A::SparseMatrix{Bool}) = EN.filter_map(zip(findnz(A)...)) do (i, j, v)
    v ? (i, j) : nothing
end

function potential_interaction(md::Model, bp::Blueprint)
    w = bp |> IT.selector |> SL.webname
    p = Symbol(:potential_, w)
    getproperty(md, p)
end

#-------------------------------------------------------------------------------------------
# Late check: the desired number of links should be checked against potential number.

function IT.bp_late_check(md::Model, bp::RandomTopology, _)
    (; L) = bp
    isnothing(L) && return
    max = potential_interaction(md, bp).n_edges
    L <= max && return
    _, s, are = nsa(max)
    checkerr(L, "There $are only $max potential link$s. Cannot ask for more."; uref = :L)
end

#-------------------------------------------------------------------------------------------
# Expand.

function IT.expand!(md::Model, bp::RandomTopology, _)
    s = IT.selector(bp)
    sp = s |> potential |> SL.is_symmetric
    (; L, C) = bp
    (; S) = md
    # The idea is to sample the desired number of links among potential links,
    # keeping in mind that symmetric cases draw samples two by two.
    pot = potential_interaction(md, bp)
    max = pot.n_edges
    sym = sp && bp.symmetry
    n_samples = if isnothing(L)
        sym ? (2 * round(Int64, C * max / 2)) : round(Int64, C * max)
    else
        sym ? L ÷ 2 : L
    end
    A = spzeros(Bool, (S, S))
    is, js, _ = findnz(pot.mask)
    samples = sample(1:max, n_samples; replace = false)
    for k in samples
        i, j = is[k], js[k]
        A[i, j] = true
        sym || continue
        A[j, i] = true
    end
    IT.expand!(md, s, A)
end

# ==========================================================================================
## XXX: move to 'competition.jl' once ready.
# ==========================================================================================
module Competition

using EcologicalNetworksDynamics.Interface: EN, SL, Network, Model
using ..NontrophicInteractions: Nti

const (s, S), (p, P) = Nti.define_web_selectors(:competition)
SL.sidenames(::S) = (:species, :species)
SL.name_variants(::S) = (:competition, :Competition)
SL.is_symmetric(::P) = true # The potential links are symmetric..
SL.is_symmetric(::S) = false # .. but the actual layer *may* not be.

"Competition links can only occur between two sessile species (producers)."
function potential_links(::Network, md::Model)
    # Credits to @Ismaël Lajaaiti.
    prods = values(md.producers.parent_index)
    ((i, j) for i in prods, j in prods if i != j) # i <-competes-> j
end

Nti.define_typical_nti(Competition, s, potential_links, :gamma)

const default_functional_form = Nti.default_competition_functional_form

const default = (;
    intensity = Nti.multiplex_defaults[:I][:competition],
    functional_form = Nti.multiplex_defaults[:F][:competition],
)

end
export Competition
