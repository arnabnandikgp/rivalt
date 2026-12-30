import CollectPrefix

namespace Program.CollectBlock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix

/-! Step an arbitrary segment, including inactive suffixes. At each
stage the acceptance predicate is the reference prefix through that stage. -/
variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {base : SvmState} {count : Ptr}

def one (b : Book) (i : Nat) : SolanaM Unit := do
  ordered (slot b.p i) i
  Collect.prepare b.ctx (slot b.p i) (cell b i)

theorem step (h : Initial b base n) (cap : i < n) (init : Built b base i s) :
    FundSpec.Spec s (one b i) (Ready b (i+1)) (Built b base (i+1)) := by
  have map := h.maps i cap s init
  obtain ⟨rows,prefixOk,mem⟩ := init
  have max := h.cap
  have size := prefixOk.parsed.size
  have ord := CollectOrder.check mem.site (i := i) (by omega)
  have prep := CollectSlot.checked mem.site (room h cap mem) map (by omega)
    (bounded rows prefixOk.valid) (by omega)
  unfold one
  apply FundSpec.Spec.map _ (CollectOrder.admit prefixOk) (fun _ _ out => out)
  apply ord.seq
  intro t order same
  subst t
  apply prep.map Iff.rfl
  rintro y _ ⟨x,next,record⟩
  exact ⟨_,CollectOrder.extend prefixOk order next,CollectPrefix.append h cap prefixOk mem record⟩

theorem offsets (b : Book) (i : Nat) :
    slot b.p (i+1) = slot b.p i+96 ∧ cell b (i+1) = cell b i+80 := by
  rw [slot,slot,cell,cell,show 154+96*(i+1) = 154+96*i+96 by omega,
    show 160+80*(i+1) = 160+80*i+80 by omega,UInt64.ofNat_add (154+96*i),
    UInt64.ofNat_add (160+80*i),← UInt64.add_assoc,← UInt64.add_assoc]
  exact ⟨rfl,rfl⟩

theorem join {op next : SolanaM Unit} {P Q : Prop} {F G : SvmState → Prop}
    (before : FundSpec.Spec s op P F) (after : ∀ t, F t → FundSpec.Spec t next Q G)
    (prev : Q → P) : FundSpec.Spec s (do op;next) Q G :=
  (before.seq (fun t _ => after t)).map ⟨fun q => ⟨prev q,q⟩,fun h => h.2⟩ (fun _ _ g => g)

theorem idle (init : Built b base i s) :
    FundSpec.Spec s (pure ()) (Ready b i) (Built b base i) := by
  refine ⟨fun _ => ⟨_,rfl⟩,?_⟩
  intro u pass
  change SvmStep.ok () s = .ok () u at pass
  cases pass
  exact ⟨⟨_,init.choose_spec.1⟩,init⟩

theorem segment (h : Initial b base count.toNat)
    (limit : i+k ≤ 16) (init : Built b base (min count.toNat i) s) :
    FundSpec.Spec s (block b.ctx (slot b.p i) (cell b i) count i k)
      (Ready b (min count.toNat (i+k))) (Built b base (min count.toNat (i+k))) := by
  induction k generalizing i s with
  | zero => exact idle init
  | succ k ih =>
    rw [block]
    have eq : (UInt64.ofNat i).toNat = i := by rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    split
    · rename_i stop
      rw [UInt64.le_iff_toNat_le,eq] at stop
      rw [show min count.toNat (i+(k+1)) = min count.toNat i by omega]
      exact idle init
    · rename_i more
      rw [UInt64.le_iff_toNat_le,eq] at more
      rw [show min count.toNat i = i by omega] at init
      rw [← (offsets b i).1,← (offsets b i).2,show i+(k+1) = i+1+k by omega]
      have a := step h (show i < count.toNat by omega) init
      have follow (u : SvmState) (built : Built b base (i+1) u) :=
        ih (i := i+1) (s := u) (by omega)
          (by rwa [show min count.toNat (i+1) = i+1 by omega])
      have joint := join a follow (CollectOrder.monotone (by omega))
      simp only [one,GovernRole.assoc] at joint
      exact joint

end Program.CollectBlock
