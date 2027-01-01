import CrossDeficitRule

namespace Program.CrossDeficitPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

def advance (a : Raw) (i : Nat) := (word a i).toNat + if byte a 213 = 0 then 1 else 0
def status (a : Raw) := if byte a 213 = 0 then 1 else byte a 213
def seq (a : Raw) := (word a 230).toNat+1
def holds (a : Raw) := Wire.read a.data 238 4+1

abbrev changeable (x : Item) :=
  x.risk.raw.account.writable = true ∧ holds x.risk.raw < 2^32 ∧
  advance x.risk.raw 222 < 2^64 ∧ advance x.risk.raw 214 < 2^64 ∧ seq x.risk.raw < 2^64

def changed (a : Raw) :=
  a.data.take 213 ++ [status a] ++ encode 8 (advance a 214) ++ encode 8 (advance a 222) ++
    encode 8 (seq a) ++ encode 4 (holds a) ++ a.data.drop 242

def gate (b : Bundle) (x : Item) : Bytes :=
  let r := x.risk.raw
  encode 8 0x5dffb8505b65ec69 ++ [7] ++ address b.ma ++ field b.s.raw 74 8 ++ encode 4 (mid x) ++
    [1] ++ encode 16 (debt x) ++ [status r] ++ encode 8 (advance r 222) ++
    encode 8 (advance r 214) ++ encode 8 (seq r)

def addMarket (target : Nat) : List Nat → List Nat
  | [] => [target]
  | h::tail => if h < target then h::addMarket target tail else target::h::tail

structure Track where
  markets : List Nat
  additions : List Item
  withheld : Int

def first (b : Bundle) : Track := ⟨held b,[],0⟩
abbrev fresh (a : Track) (x : Item) := 0 < debt x ∧ mid x ∉ a.markets
abbrev ready (a : Track) (x : Item) :=
  Portfolio.within (Portfolio.pending x.leg) Portfolio.coefficientLimit = true ∧
  Portfolio.within (trading x) Portfolio.coefficientLimit = true ∧
  (fresh a x → changeable x ∧ a.markets.length < 16)

def next (a : Track) (x : Item) : Track :=
  if fresh a x then ⟨addMarket (mid x) a.markets,a.additions ++ [x],a.withheld + max (claim x) 0⟩
  else ⟨a.markets,a.additions,a.withheld + if byte x.risk.raw 213 = 0 then 0 else max (claim x) 0⟩

/-- Keep the exact attempted gate prefix even when a later check refuses. -/
def scan (a : Track) : List Item → Track × Bool
  | [] => (a,true)
  | x::tail => if ready a x then scan (next a x) tail else (a,false)

def step (b : Bundle) := (word b.s.raw 90).toNat+1
def sequence (b : Bundle) := (word b.ma.raw 101).toNat+1

def enc128 (x : Int) := encode 16 (x % 2^128).toNat
def signal (b : Bundle) (xs : List Item) (a : Track) :=
  let normal := surplus b xs
  encode 8 0x8e1fc72560a109d3 ++ [7] ++ address b.ma ++ field b.s.raw 74 8 ++
    encode 8 (step b) ++ encode 8 (sequence b) ++ [0] ++ enc128 normal ++
    enc128 (normal-a.withheld*10000)

def revision (b : Bundle) :=
  b.ma.raw.data.take 101 ++ encode 8 (sequence b) ++ b.ma.raw.data.drop 109

def session (b : Bundle) (a : Track) :=
  b.s.raw.data.take 90 ++ encode 8 (step b) ++ [0] ++ encode 4 a.markets.length ++
    a.markets.flatMap (encode 4) ++ b.s.raw.data.drop (103+4*a.markets.length)

def rewrite (a : Track) (r : Row) :=
  if a.additions.any (fun x => x.risk.raw.account.key == r.raw.account.key) then
    {r with raw := {r.raw with data := changed r.raw}}
  else r

def output (b : Bundle) (a : Track) : Bundle :=
  {b with ma := {b.ma with raw := {b.ma.raw with data := revision b}},
          s := {b.s with raw := {b.s.raw with data := session b a}}}

abbrev finish (b : Bundle) (rest : List Row) (xs : List Item) (a : Track) :=
  prior b < a.markets.length ∧ (rest.map (·.raw.account.key)).all (used xs).contains = true ∧
  step b < 2^64 ∧ sequence b < 2^64

abbrev fits (b : Bundle) (a : Track) := 103+4*a.markets.length ≤ b.s.raw.data.length

def result (b : Bundle) (rest : List Row) (xs : List Item) (a : Track) (ok : Bool) :
    Option (List Row) × List Bytes :=
  let gates := a.additions.map (gate b)
  if ok = true ∧ finish b rest xs a then
    (if fits b a then some (rows (output b a) (rest.map (rewrite a))) else none,
      gates ++ [signal b xs a])
  else (none,gates)

def attempt (rt : Runtime) (slot : UInt64) (ix : Bytes) (all : List Row) :
    Option (List Row) × List Bytes :=
  match all with
  | d::ma::s::rest =>
    let b : Bundle := ⟨d,ma,s⟩
    match inspect rt slot ix b rest with
    | none => (none,[])
    | some xs =>
      let (a,ok) := scan (first b) xs
      result b rest xs a ok
  | _ => (none,[])

end Program.CrossDeficitPlan
