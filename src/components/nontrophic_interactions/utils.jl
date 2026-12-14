"""
Construct default web selector + associated `potential_`.
This unfortunately has to be extracted from the next
because julia needs to reach toplevel between the two.
"""
function define_web_selectors(webname::Symbol)
    s, S = SL.Web(webname)
    w = SL.webname(s)
    p, P = SL.Web(Symbol(:potential_, w))
    eval(
        quote
            $SL.is_symmetric(::$S) = false # (= not in the *general* case)
            $SL.is_sparse(::$S) = true
            $SL.name_variants(::$P) =
                Symbol.((:potential_, :Potential), $SL.name_variants($s))
            $SL.component(::$P) = $EN.Foodweb
            $SL.sidenames(::$P) = (:species, :species)
            $SL.is_sparse(::$P) = true
            $SL.is_symmetric(::$P) = false
        end,
    )
    (s, S), (p, P)
end

"Parent of components bringing NTI topology layer."
abstract type LayerTopology <: Component end

"""
Blueprints expanding into a random NTI topology according to the relevant model
with the given desired number of links `L` or connectance `C`.
Careful that this random expansion yields possible
`model + blueprint != same_model + same_blueprint`.
"""
abstract type RandomTopology <: Blueprint end
"The NTI name for the given blueprint or component (type), if relevant."
nti_name(cp::LayerTopology) = nti_name(typeof(cp))
nti_name(bp::RandomTopology) = nti_name(typeof(bp))

"""
Typical setup for a collection of components and blueprints
bringing a new non-trophic layer to the network.
"""
function define_typical_nti(mod::Module, s::SL.Web, p::SL.Web, potential_links::Function)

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

    w = SL.webname(s) |> Meta.quot
    blueprints = [
        mod.eval(
            (
                quote
                    module Blueprints
                    using EcologicalNetworksDynamics.Interface:
                        IT, SL, Blueprint, Option, @bp_construct
                    const s, w, Nti = $s, $w, $Nti
                    mutable struct Random <: $RandomTopology
                        L::Option{Int64}   # Conceptually a..
                        C::Option{Float64} # .. runtime-checked enum.
                        symmetry::Bool
                        @bp_construct Random
                    end
                    IT.register_blueprint(Random, "random model"; s)
                    Nti.nti_name(::Type{<:Random}) = w
                    export Random
                    end
                end
            ).args |> last,
        ),
    ]

    # The actual topology component brings effective links to the model.
    Topology, _Topology = IT.define_reflexive_web_component(mod, s;
        componentname = :Topology,
        requires = [EN.Foodweb],
        blueprints,
        super = LayerTopology,
    )

    eval(quote
        $Nti.nti_name(::$_Topology) = $w
    end)

    # Extra indirection required to perform further late-checking.
    for BP in [Topology.Matrix, Topology.Adjacency]
        eval(
            quote
                $IT.bp_late_check(md::Model, BP::$BP, data) =
                    Nti.nti_late_check(md::Model, BP, data)
            end,
        )
    end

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

function IT.construct(bp::Type{<:RandomTopology}, args...; kwargs...)
    w = nti_name(bp)
    try
        Nti.parse_random_links_arguments(w, kwargs)
    catch e
        e isa Mx.Use2DErr || rethrow(e)
        checkerr(e.mess, rethrow)
    end
end

function parse_random_links_arguments(int, kwargs)
    args = Mx.parse_multiplex_parameter_for_interaction(int, kwargs;
        check = check_parsed_random_links_arguments)
    args = MultiplexParametersDict{Any}(args)
    L = pop!(args, :L, nothing)
    C = pop!(args, :C, nothing)
    sym = pop!(args, :s, multiplex_defaults[:s][int])
    isnothing(C) || urefguard(:C) do
        IT.fraction(Float64, C)
    end
    isnothing(L) || urefguard(:L) do
        IT.non_negative(Int, L)
        sym && L % 2 != 0 && checkerr(L,
            "The desired number of links \
             in a symmetric context should be even.")
    end
    (L, C, sym)
end

# Extract L/C/symmetry from kwargs, guarding against inconsistencies.
function check_parsed_random_links_arguments(args, int, _)
    isnothing(int) && throw("BUG: should only be called in explicit interaction context.")
    args = args[int]
    given(p) = haskey(args, p)
    if given(:L) && given(:C)
        (Larg, L) = args[:L]
        (Carg, C) = args[:C]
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
    (; L, C, symmetry) = bp
    int = nti_name(bp)
    try
        parse_random_links_arguments(int, pairs(filter(!isnothing, (; L, C, symmetry))))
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
    A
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
    (; L, C, symmetry) = bp
    (; S) = md
    # The idea is to sample the desired number of links among potential links,
    # keeping in mind that symmetric cases draw samples two by two.
    # HERE: trouble: the `symmetry` parameter should not even exist
    # if the underlying potential matrix is not symmetric in general.
    # This happens at least for refuge and facilitation.
    # It makes no sense to require sym = true in this case.
    pot = potential_interaction(md, bp)
    max = pot.n_edges
    n_samples = if isnothing(L)
        symmetry ? (2 * round(Int64, C * max / 2)) : round(Int64, C * max)
    else
        symmetry ? L ÷ 2 : L
    end
    A = spzeros(Bool, (S, S))
    is, js, _ = findnz(pot.mask)
    samples = sample(1:max, n_samples; replace = false)
    for k in samples
        i, j = is[k], js[k]
        A[i, j] = true
        symmetry || continue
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

"Competition links can only occur between two sessile species (producers)."
function potential_links(::Network, md::Model)
    # Credits to @Ismaël Lajaaiti.
    prods = values(md.producers.parent_index)
    ((i, j) for i in prods, j in prods if i != j) # i <-competes-> j
end

Nti.define_typical_nti(Competition, s, p, potential_links)

const default = (;
    intensity = Nti.multiplex_defaults[:I][:competition],
    functional_form = Nti.multiplex_defaults[:F][:competition],
)

end
export Competition
