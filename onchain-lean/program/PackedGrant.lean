import PackedParents

namespace Program.PackedGrant
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (number cost permitted)
open StartRule (allowed)
open AccountView (keyPtr dataPtr)
open GovernInput (Frame keyAfter below compose)
open OwnerScratch (keepInput)
open MakerClock (stamp)
open PackedParents (Context parents valid)
variable {s t u : SvmState} {x m pos pid ix height : Ptr} {a b c : Row} {msg : Bytes}
    {rt : StartRule.Runtime}

abbrev controls (rt : StartRule.Runtime) (msg : Bytes) (a b : Row) :=
  rt.env.height = 1 ∧ number msg < 2 ∧ allowed a.raw.account.key b.raw rt.now

def authorize (x m ix height : Ptr) : SolanaM UInt8 := do
  SolanaM.require (height == 1) 6025
  let n ← loadU8 ix 8
  SolanaM.require (n < 2) 6011
  OrderStart.grant (keyPtr x) (dataPtr m)
  return n

def check (x m pos pid ix height : Ptr) : SolanaM UInt8 := do
  parents m pos pid
  authorize x m ix height

theorem priceAndChecks : permitted rt msg a b c ↔
    cost rt ≤ a.funds.toNat ∧ valid rt b c ∧ controls rt msg a b := by
  simp only [permitted,valid,PackedPosition.linked,controls,and_assoc]

variable (q : Context s x m pos pid rt a b c) (data : BytesAt s ix msg)
    (hi : s.stackSp.toNat ≤ ix.toNat) (width : 9 ≤ msg.length)
    {n : UInt8}
include q data hi width

theorem auth (f : Frame s t 224) :
    authorize x m ix rt.env.height t = .ok n u ↔
      controls rt msg a b ∧ n = number msg ∧ u = stamp t := by
  have lev := f.level
  have al := q.base.clock.aligned
  have low := q.base.clock.below
  have room := q.room
  have clk : StartGrant.Clock t rt.now :=
    ⟨by omega,by omega,by omega,by
      rw [show t.unixTimestamp = s.unixTimestamp from congrArg Prod.fst f.trace,q.base.clock.now]⟩
  have grant := StartGrant.grant clk (keyAfter q.base.payer f)
    (keepInput q.base.data q.base.high (below f)) (by have := q.base.high;omega) q.base.size
  have signed := keepInput data hi (below f)
  have read : t.readU8 (ix+8) = number msg := by
    rw [number,List.getElem?_eq_getElem (by omega)]
    exact signed.data 8 (by omega)
  simp only [authorize,bind_ok_iff,OwnerContext.one,require_ok_iff,loadU8_ok_iff,
    pure_ok_iff,beq_iff_eq,decide_eq_true_eq,controls]
  constructor
  · rintro ⟨_,⟨height,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨small,rfl⟩,_,ok,rfl,rfl⟩
    rw [grant] at ok
    split at ok
    · rename_i yes
      cases ok
      exact ⟨⟨height,read ▸ small,yes⟩,read,rfl⟩
    · contradiction
  · rintro ⟨⟨top,small,yes⟩,rfl,rfl⟩
    exact ⟨_,⟨top,rfl⟩,_,_,⟨read.symm,rfl⟩,_,⟨small,rfl⟩,_,by rw [grant,ite_eq_left yes],rfl,rfl⟩

theorem checked (ok : check x m pos pid ix rt.env.height s = .ok n u) :
    valid rt b c ∧ controls rt msg a b ∧ n = number msg ∧ Frame s u 264 := by
  obtain ⟨⟨⟩,t,op,last⟩ := (bind_ok_iff ..).mp ok
  have first := PackedParents.check q
  have f := first.frame t op
  obtain ⟨ctrl,rfl,rfl⟩ := (auth q data hi width f).mp last
  have clk : StartGrant.Clock t rt.now := by
    have lev := f.level
    have al := q.base.clock.aligned
    have low := q.base.clock.below
    have room := q.room
    exact ⟨by omega,by omega,by omega,by
      rw [show t.unixTimestamp = s.unixTimestamp from congrArg Prod.fst f.trace,q.base.clock.now]⟩
  exact ⟨first.iff.mp ⟨_,op⟩,ctrl,rfl,compose f (StartGrant.read clk).2.1⟩

theorem possible (ok : valid rt b c) (ctrl : controls rt msg a b) :
    ∃ t, check x m pos pid ix rt.env.height s = .ok (number msg) t := by
  have first := PackedParents.check q
  obtain ⟨u,op⟩ := first.iff.mpr ok
  exact ⟨_,(bind_ok_iff ..).mpr ⟨(),u,op,
    (auth q data hi width (first.frame u op)).mpr ⟨ctrl,rfl,rfl⟩⟩⟩

end Program.PackedGrant
