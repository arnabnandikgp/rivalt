import PackedPosition

namespace Program.PackedParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (positionSeeds)
open StartRule (live marginSeeds)
open AccountView (keyPtr dataPtr)
open GovernInput (keyAfter below)
open CollectSequence (bind)
open OwnerScratch (keepInput)
open GovernCheck (Spec)
variable {s t u : SvmState} {x m pos p pid : Ptr} {a b c : Row} {rt : StartRule.Runtime} {len : Ptr}

def mode (m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (dataPtr m) 78) == 0) 6006

def parents (m pos pid : Ptr) : SolanaM Unit := do
  OrderStart.marginKey m pid
  OrderStart.current (dataPtr m)
  mode m
  PackedStart.position m pos pid

abbrev valid (rt : StartRule.Runtime) (b c : Row) :=
  rt.env.derive (marginSeeds b.raw) = some b.raw.account.key ∧
    live b.raw ∧ byte b.raw 78 = 0 ∧
    rt.env.derive (positionSeeds b.raw c.raw) = some c.raw.account.key ∧
    PackedPosition.linked b c

structure Context (s : SvmState) (x m pos pid : Ptr) (rt : StartRule.Runtime)
    (a b c : Row) : Prop where
  base : StartLate.Context s x m pid rt a b
  position : Address.Stored s (keyPtr pos) c.raw.account.key
  high : s.stackSp.toNat ≤ (dataPtr pos).toNat
  data : BytesAt s (dataPtr pos) c.raw.data
  len : c.raw.data.length = 157
  room : 265 ≤ s.stackSp.toNat
  lookup : ∀ u, OrderStart.marginKey m pid s = .ok () u →
    OwnerPosition.key u m pos pid = rt.env.derive (positionSeeds b.raw c.raw)

theorem isolated (bytes : BytesAt s (dataPtr m) b.raw.data) (wide : 150 ≤ b.raw.data.length) :
    mode m s = .ok () t ↔ byte b.raw 78 = 0 ∧ t = s := by
  have p : loadU8 (dataPtr m) 78 s = .ok (byte b.raw 78) s :=
    (loadU8_ok_iff ..).mpr ⟨(AccountImage.asByte bytes 78 (by omega)).symm,rfl⟩
  rw [mode,bind p,require_ok_iff,beq_iff_eq]

theorem check (q : Context s x m pos pid rt a b c) :
    Spec s (parents m pos pid s) 224 (valid rt b c) := by
  have room := q.room
  have addr := StartSeeds.recordAddress (pid := pid) q.base.margin (by omega)
  rw [q.base.derive] at addr
  unfold parents valid
  refine GovernCheck.combine (b := 120) addr ?_
  intro u op f
  have bytes := keepInput q.base.data q.base.high (below f)
  have size := q.base.size
  refine GovernCheck.before (fun _ => StartLate.current bytes (by omega)) ?_
  refine GovernCheck.before (fun _ => isolated bytes size) ?_
  rw [← q.lookup u op]
  have top := f.level
  exact PackedPosition.check (keyAfter q.base.margin f) (keyAfter q.position f)
    (keepInput q.data q.high (below f)) q.len (by have := q.high;omega) (by omega)

end Program.PackedParents
