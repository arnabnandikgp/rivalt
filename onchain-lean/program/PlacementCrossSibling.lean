import PlacementCrossPosition

namespace Program.PlacementCrossSibling
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book)
open PlacementCrossFrame (State Frame)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossPosition (position valid cost)
open PlacementCrossFlag (blocked restrict)
open PlacementPreview (sound)
open CollectSequence (bind)

variable {b : Book} {s t u : SvmState} {keys : List Key} {xs : List Row}
    {flag : Bool} {risk : Raw} {a : Ptr} {i : Nat}

/-- The executable accumulator prepends a row algebraically. Express
the same two sums in the original margin order for selected pricing. -/
theorem append {x : Row} (h : PlacementAppend.Balance s a (x::xs)) :
    PlacementAppend.Balance s a (xs ++ [x]) := by
  constructor
  · rw [h.weighted];simp [PlacementWeights.weights,Nat.add_comm]
  · rw [h.debit];simp [PlacementLoss.losses,Nat.add_comm]

def record (ctx p a : Ptr) : SolanaM Unit := do
  PlacementPortfolio.sibling (ctx+160) p a
  restrict ctx p a

def after (b : Book) (i : Nat) (keys : List Key) (xs : List Row) (flag : Bool) (risk : Raw)
    (t : SvmState) :=
  State b t (marks b i keys) (xs ++ [CollectRates.row b.m risk i])
    (flag || blocked b.m risk i)

theorem add (h : State b s (marks b i keys) xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16) (cap : i < 16)
    (ok : Quote b i risk) (leg : valid b i)
    (im : BytesAt s a risk.data) (width : risk.data.length = 243) (low : 0x400000000 ≤ a.toNat) :
    ∃ t, record b.ctx (slot b.p i) a s = .ok () t ∧
      after b i keys xs flag risk t ∧ Frame b s t 0 := by
  have data := PlacementCrossPosition.fields h hi cap ok im width low
  have good : ∀ x ∈ CollectRates.row b.m risk i :: xs, sound x = true := by
    intro x mem
    rcases List.mem_cons.mp mem with rfl | prev
    · exact PlacementCrossPosition.sound ok leg
    · exact prior x prev
  have p := PlacementCrossFrame.pos hi
  obtain ⟨u,op,fr,out⟩ := PlacementExposure.other (by unfold PlacementArea.Space;omega) data h.sums
    good (by rw [List.length_cons];omega)
  obtain ⟨next,first⟩ := PlacementCrossFrame.update h.site hi fr h.restricted (append out)
  have img : BytesAt u a risk.data := FundEvent.move im (fun j ge _ => fr.keep j (.inr (by omega)))
  obtain ⟨t,mark,result,last⟩ := PlacementCrossFlag.run next hi img width cap
  exact ⟨t,by rw [record,bind op];exact mark,result,first.follow last⟩

def handle (ctx p : Ptr) : SolanaM Unit := do
  let a ← Collect.snapshot ctx p
  position p
  record ctx p a

theorem finish (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 240 ≤ s.stackSp.toNat) (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16)
    (cap : i < 16) (ok : Quote b i risk) (loc : Located b s t i keys a risk) :
    FundSpec.Spec t (do position (slot b.p i);record b.ctx (slot b.p i) a) (valid b i)
      (fun y => after b i keys xs flag risk y ∧ Frame b s y (192+cost b i)) := by
  have seen := PlacementCrossFrame.lookup h hi loc.effect loc.view
  have depth := loc.effect.level
  have check := PlacementCrossPosition.checked seen hi (by omega) cap
  apply FundSpec.Spec.map _ (show valid b i ↔ valid b i ∧ True by simp) (fun _ _ result => result)
  apply check.seq
  rintro u leg ⟨post,fr⟩
  have stable := fr.stable loc.view.lo hi
  have im : BytesAt u a risk.data :=
    FundEvent.move loc.image (fun j ge _ => stable j (Nat.le_trans loc.low ge))
  obtain ⟨y,op,out,last⟩ := add post hi prior len cap ok leg im loc.width loc.low
  exact FundSpec.build op ⟨out,((Frame.lookup loc.effect).follow fr).follow last⟩

theorem checked (h : State b s keys xs flag) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 240 ≤ s.stackSp.toNat) (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16)
    (cap : i < 16) (map : Mapped b s i) :
    FundSpec.Spec s (handle b.ctx (slot b.p i)) ((∃ risk, Quote b i risk) ∧ valid b i)
      (fun y => ∃ risk, Quote b i risk ∧ after b i keys xs flag risk y ∧
        Frame b s y (192+cost b i)) := by
  have lookup {a : Ptr} {t : SvmState} := PlacementCrossSnapshot.committed (t:=t) (a:=a) h.site (by omega) map cap
  constructor
  · rintro ⟨⟨risk,quote⟩,leg⟩
    obtain ⟨a,t,op⟩ := PlacementCrossSnapshot.complete h.site (by omega) map cap quote
    obtain ⟨_,ok,loc⟩ := lookup op
    rw [handle,bind op]
    exact (finish h hi space prior len cap ok loc).complete leg
  · intro y op
    rw [handle,bind_ok_iff] at op
    obtain ⟨a,t,read,run⟩ := op
    obtain ⟨risk,ok,loc⟩ := lookup read
    obtain ⟨leg,out⟩ := (finish h hi space prior len cap ok loc).committed run
    exact ⟨⟨⟨_,ok⟩,leg⟩,_,ok,out⟩

end Program.PlacementCrossSibling
