import PlacementCrossSibling
import CollectOrder

namespace Program.PlacementCrossVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open PlacementCrossFrame (State Frame)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Mapped marks)
open PlacementCrossPosition (position valid cost)
open PlacementCrossFlag (blocked)
open PlacementCrossSibling (handle)
open PlacementPreview (sound)
open CollectSequence (bind)

variable {b : Book} {s t : SvmState} {target : Ptr} {keys : List Key}
    {xs : List Row} {flag : Bool} {i : Nat}

def ordinal (i : Nat) := UInt64.ofNat i

theorem address (site : CollectSite.Site s b.ctx b.p b.e b.c b.m b.xs keys) (cap : i < 16) :
    inputAddr (PlacementInsert.ptr b.p (ordinal i)) 96 s = .ok (slot b.p i) s := by
  have low := site.above
  have top := site.margin.fits
  have size := site.size
  have pos : (slot b.p i).toNat = b.p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have eq : PlacementInsert.ptr b.p (ordinal i) = slot b.p i := by
    rw [slot,UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc]
    rfl
  rw [eq]
  exact inputAddr_ok (by omega) (by change (slot b.p i).toNat+96 < 2^64;omega) s

def step (b : Book) (target : Ptr) (i : Nat) : SolanaM Unit := do
  CollectGroup.ordered (slot b.p i) i
  if target = ordinal i then position (slot b.p i)
  else handle b.ctx (slot b.p i)

def route (hit : Bool) (snap : SolanaM Ptr) (read : SolanaM Ptr)
    (check : Ptr → SolanaM Unit) (keep : Ptr → SolanaM Unit) : SolanaM Unit :=
  let tail := fun a => do
    let q ← read
    check q
    if hit then keep a
  if hit then snap >>= tail else pure 0 >>= tail

theorem routed (hit : Bool) (snap : SolanaM Ptr) (read : SolanaM Ptr)
    (check : Ptr → SolanaM Unit) (keep : Ptr → SolanaM Unit) :
    route hit snap read check keep =
      if hit then snap >>= fun a => (read >>= check) >>= fun _ => keep a
      else read >>= check := by
  cases hit
  · simp only [route,Bool.false_eq_true,ite_false,CreateInvoke.pureBind,CollectGroup.unit]
  · simp only [route,ite_true,GovernRole.assoc]

def branch (ctx p target j : Ptr) :=
  route (target != j) (Collect.snapshot ctx p) (loadU64 p 4)
    (fun q => Collect.position p (PlacementPortfolio.size q) (PlacementDraft.short q))
    (PlacementCrossSibling.record ctx p)

theorem select (ctx p target j : Ptr) :
    branch ctx p target j = if target = j then position p else handle ctx p := by
  rw [branch,routed]
  by_cases eq : target = j
  · rw [ite_eq_left eq,ite_eq_right (fun bad => (bne_iff_ne.mp bad) eq)];rfl
  · rw [ite_eq_right eq,ite_eq_left (bne_iff_ne.mpr eq)];rfl

theorem split (site : CollectSite.Site s b.ctx b.p b.e b.c b.m b.xs keys)
    (target : Ptr) (cap : i < 16) :
    PlacementMarkets.visit b.ctx b.p target (ordinal i) s = step b target i s := by
  have zero : ordinal i > 0 ↔ (i != 0) = true := by
    rw [ordinal,gt_iff_lt,UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt (by omega),bne_iff_ne];omega
  rw [PlacementMarkets.visit,bind (address site cap),step,← select,CollectGroup.ordered]
  by_cases pos : ordinal i > 0
  · rw [ite_eq_left pos,ite_eq_left (zero.mp pos)]
    simp only [GovernRole.assoc]
    rfl
  · rw [ite_eq_right pos,ite_eq_right (mt zero.mpr pos),CreateInvoke.pureBind]
    rfl

def Allowed (b : Book) (target : Ptr) (i : Nat) :=
  Ordered b i ∧ valid b i ∧ (target ≠ ordinal i → ∃ risk, Quote b i risk)

/-- The selected slot is still ordered and validated. Only a sibling
consumes extra witnesses, contributes to the totals or sets the flag. -/
def Result (b : Book) (target : Ptr) (i : Nat) (s : SvmState) (keys : List Key)
    (xs : List Row) (flag : Bool) (t : SvmState) :=
  if target = ordinal i then State b t keys xs flag ∧ Frame b s t (cost b i)
  else ∃ risk, Quote b i risk ∧ PlacementCrossSibling.after b i keys xs flag risk t ∧
    Frame b s t (192+cost b i)

theorem checked (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 240 ≤ s.stackSp.toNat) (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16)
    (cap : i < 16) (map : target ≠ ordinal i → Mapped b s i) :
    FundSpec.Spec s (PlacementMarkets.visit b.ctx b.p target (ordinal i)) (Allowed b target i)
      (Result b target i s keys xs flag) := by
  have order := CollectOrder.check h.site cap
  have body : FundSpec.Spec s (step b target i) (Allowed b target i)
      (Result b target i s keys xs flag) := by
    unfold step Allowed
    apply order.seq
    rintro t _ rfl
    by_cases same : target = ordinal i
    · rw [ite_eq_left same]
      apply (PlacementCrossPosition.checked h hi (by omega) cap).map
      · simp [same]
      · intro u _ out
        rw [Result,ite_eq_left same];exact out
    · rw [ite_eq_right same]
      apply (PlacementCrossSibling.checked h hi space prior len cap (map same)).map
      · simp [same,and_comm]
      · intro u _ out
        rw [Result,ite_eq_right same];exact out
  exact ⟨fun ok => by rw [split h.site target cap];exact body.complete ok,
    fun op => body.committed (by rw [← split h.site target cap];exact op)⟩

end Program.PlacementCrossVisit
