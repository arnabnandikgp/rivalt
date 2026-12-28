import CreateListHost

namespace Program.CreateListBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance CreateFresh CreateBank CreateSingle CreateListHost

/-! The second lookup reuses the first descriptor array with a new
six-byte tag. Its System call can spend only the first call's remainder.
The second destination is checked for freshness before either call. -/

abbrev buf (s : SvmState) := s.stackSp-160
def args (s : SvmState) (msg : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let u := OwnerScratch.pair (t.writeU64 (p+145) 0x74656b72616d) p 0 (p+145) 6
  OwnerScratch.pair u p 16 (msg+8) 4
def swap (t v : SvmState) := v.writeU64 (buf t+145) 0x65746174736d

abbrev First (t v : SvmState) (g m sys pid msg : Ptr) (mb : UInt8) :=
  Opened t (args t msg) v g m sys pid (buf t) 2 83 mb
abbrev Second (t v w : SvmState) (g st sys pid : Ptr) (sb : UInt8) :=
  Opened v (swap t v) w g st sys pid (buf t) 2 51 sb

structure Context (t : SvmState) (g m st sys pid msg : Ptr) (e : Env) (o a r y : Raw)
    (id : UInt32) : Prop where
  market : Mapping t (args t msg) g m sys pid (buf t) 2 83 e o a y (marketSeeds id)
  pre : CreateFresh.Linked t g st sys o r y 0
  state : ∀ v mb, First t v g m sys pid msg mb →
    Mapping v (swap t v) g st sys pid (buf t) 2 51 e o r y (stateSeeds id)
  schedule : ∀ v mb, First t v g m sys pid msg mb → v.rent = t.rent

abbrev costBoth (t : SvmState) := cost t 83 + cost t 51

def Permits (t : SvmState) (g : Ptr) (e : Env) (o a r y : Raw)
    (id : UInt32) (mb sb : UInt8) :=
  Ready o a y 0 ∧ Ready o r y 0 ∧
  e.derive (marketSeeds id) = some (a.account.key,mb) ∧
  e.derive (stateSeeds id) = some (r.account.key,sb) ∧ costBoth t ≤ funds t g

variable {t v w : SvmState} {g m st sys pid msg : Ptr} {e : Env}
    {o a r y : Raw} {id : UInt32} {mb sb : UInt8}

theorem paid (h : Context t g m st sys pid msg e o a r y id)
    (one : First t v g m sys pid msg mb) (two : Second t v w g st sys pid sb) :
    Permits t g e o a r y id mb sb ∧
    Allocated v g m pid 83 o.account.key e.runtime.clearing (funds t g) (cost t 83) ∧
    Allocated w g st pid 51 o.account.key e.runtime.clearing (funds v g) (cost t 51) ∧
    funds w g = funds t g - costBoth t := by
  obtain ⟨⟨ra,ma,first⟩,market⟩ := allocation h.market one
  obtain ⟨⟨rr,rs,second⟩,state⟩ := allocation (h.state v mb one) two
  have eq : cost v 51 = cost t 51 := by unfold cost;rw [h.schedule v mb one]
  rw [eq,market.debit] at second
  rw [eq] at state
  refine ⟨⟨ra,rr,ma,rs,by unfold costBoth;omega⟩,market,state,?_⟩
  rw [state.debit,market.debit,Nat.sub_sub]

theorem fundedBoth (h : Context t g m st sys pid msg e o a r y id)
    (perm : Permits t g e o a r y id mb sb) :
    ∃ v w, First t v g m sys pid msg mb ∧ Second t v w g st sys pid sb := by
  obtain ⟨ra,rr,ma,rs,budget⟩ := perm
  unfold costBoth at budget
  obtain ⟨v,one⟩ := (admissible h.market).mpr ⟨ra,ma,by omega⟩
  have eq : cost v 51 = cost t 51 := by unfold cost;rw [h.schedule v mb one]
  have market := (allocation h.market one).2
  obtain ⟨w,two⟩ := (admissible (b := sb) (h.state v mb one)).mpr
   ⟨rr,rs,by rw [eq,market.debit];omega⟩
  exact ⟨v,w,one,two⟩

end Program.CreateListBank
