import CrossDeficitDiscover

namespace Program.CrossDeficitReview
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

open CollectSequence (bind refused)
open CrossDeficitRead (pos)
open CrossDeficitPortfolio (snapshot visit)
open CrossDeficitSnapshot (locate authenticate pass Found)
open CrossDeficitBalance (Balance)
open PlacementPreview (sound)
open BankTrace (Silent)
variable {s t u : SvmState} {ctx ma addr : Ptr} {i : Nat}

open CrossDeficitDiscover (Candidate directory permitted row)
open CrossDeficitEligibility (Current)

structure Located (s t : SvmState) (ctx ma : Ptr) (rt : Runtime) (slot : Ptr)
    (b : Bundle) (i : Nat) (c : Candidate) (f : Found) (xs : List Item) : Prop where
  fetch : locate ctx (pos ma i) s = .ok f t
  quiet : traceOf t = traceOf s
  rows : CrossDeficitQuote.Inputs t ctx ma f.d f.buf f.st f.risk rt slot b i c.key c.state c.risk
  pid : Address.Stored t f.pid rt.env.program
  space : t.stackSp.toNat ≤ ACC_MEM_LO.toNat
  floor : 48 ≤ t.stackSp.toNat
  frame : t.stackSp.toNat ≤ (ctx+160).toNat
  low : (ctx+160).toNat+96 ≤ ma.toNat
  high : (ctx+160).toNat+96 ≤ (dataPtr f.risk).toNat
  room : 154+96*i+96 ≤ b.ma.raw.data.length
  prior : Balance t (ctx+160) b xs

structure Fields (s : SvmState) (ctx ma : Ptr) (rt : Runtime) (slot : Ptr)
    (b : Bundle) (rest : List Row) (i : Nat) (xs : List Item) : Prop where
  small : i < 16
  cursor : inputAddr (pos ma i) 96 s = .ok (pos ma i) s
  known : ∀ y ∈ xs, sound y.leg = true
  count : xs.length = i
  service : match directory rt b rest i with
    | none => ∃ code t, locate ctx (pos ma i) s = .err code t ∧ traceOf t = traceOf s
    | some c => ∃ f t, Located s t ctx ma rt slot b i c f xs

def compare (ctx p i : Ptr) : SolanaM Unit := do
  if i > 0 then
    if (← loadU32 (p-96) 0) >= (← loadU32 p 0) then storeU64 ctx 16 1

theorem parts (h : Fields s ctx ma rt slot b rest i xs) :
    visit ctx ma (UInt64.ofNat i) s = (do
      let risk ← snapshot ctx (pos ma i)
      let _ ← CancelKeeperRow.add (ctx+160) (pos ma i) risk false
      compare ctx (pos ma i) (UInt64.ofNat i) : SolanaM Unit) s := by
  have small := h.small
  rw [visit,CrossDeficitRead.atIndex,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega),bind h.cursor]
  rfl

theorem compared (ctx p i : Ptr) (s : SvmState) :
    ∃ t, compare ctx p i s = .ok () t ∧ traceOf t = traceOf s := by
  rw [compare]
  split
  · rw [bind (RouteRule.intLoad ..),bind (RouteRule.intLoad ..)]
    split <;> exact ⟨_,rfl,rfl⟩
  · exact ⟨_,rfl,rfl⟩

structure Reviewed (s t : SvmState) (ctx ma : Ptr) (b : Bundle) (i : Nat)
    (xs : List Item) (x : Item) : Prop where
  stages : ∃ u v w k, k ≤ 48 ∧ GovernInput.Frame u v k ∧ PlacementArea.Frame v w (ctx+160) ∧
    Balance w (ctx+160) b (xs++[x]) ∧ compare ctx (pos ma i) (UInt64.ofNat i) w = .ok () t
  quiet : traceOf t = traceOf s

end Program.CrossDeficitReview
