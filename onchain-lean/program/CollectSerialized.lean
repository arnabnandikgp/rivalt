import CollectRates

namespace Program.CollectSerialized
open LeanSVM LeanSVM.Verify Rivalt Venue Portfolio CashWire OwnerImage ActivateProof CollectRow

/-! The selected snapshot and serialized slot are inputs. The
source derives the rates, leg checks, signed pending limit and net
settlement. Directory selection, freshness and the portfolio loop
are outside this result. -/
def step (slot a r : Ptr) : SolanaM Unit := do
  CollectRates.check a
  CollectRow.run slot a r

structure Images (s : SvmState) (p a r : Ptr) (m risk : Raw) : Prop where
  margin : BytesAt s p m.data
  ml : m.data.length = 1698
  snapshot : BytesAt s a risk.data
  rl : risk.data.length = 243
  room : 80 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ r.toNat
  marginAbove : r.toNat+64 ≤ p.toNat
  riskAbove : r.toNat+64 ≤ a.toNat

variable {s : SvmState} {p a r : Ptr} {m risk : Raw} {i : Nat}

def slot (p : Ptr) (i : Nat) := p+UInt64.ofNat (154+96*i)

theorem source (im : Images s p a r m risk) (small : i < 16)
    (ok : ActivateBounds.Valid risk) :
    Source s (slot p i) a r (CollectRates.row m risk i) := by
  obtain ⟨margin,ml,snap,rl,room,above,next,high⟩ := im
  have ms := margin.1
  have rs := snap.1
  have off : (slot p i).toNat = p.toNat+(154+96*i) := u64_add_ofNat_toNat_noWrap (by omega)
  have index : (a+181).toNat = a.toNat+181 := u64_add_ofNat_toNat_noWrap (k := 181) (by omega)
  exact ⟨room,above,by omega,by omega,by omega,by unfold WideMemory.Fits;omega,
    CollectLeg.decoded margin ml i small,FundSigned.decode snap 181 (by omega),
    (CollectRates.valid m risk i).mp ok⟩

theorem checked (im : Images s p a r m risk) (small : i < 16) :
    let x := CollectRates.row m risk i
    FundSpec.Spec s (step (slot p i) a r) (Portfolio.valid x = true)
      (fun t => Result s t r x) := by
  intro x
  have gate : FundSpec.Spec s (CollectRates.check a) (ActivateBounds.Valid risk) (fun t => t = s) :=
    ⟨fun ok => ⟨_,(CollectRates.checked im.snapshot im.rl _).mpr ⟨ok,rfl⟩⟩,
      fun h => (CollectRates.checked im.snapshot im.rl _).mp h⟩
  have needed : Portfolio.valid x = true → ActivateBounds.Valid risk := by
    rw [CollectRates.valid m risk i]
    change Portfolio.valid x = true → Rates x
    simp only [Portfolio.valid,Rates,Bool.and_eq_true,decide_eq_true_eq]
    grind
  unfold step
  apply FundSpec.Spec.map _ (show Portfolio.valid x = true ↔
      ActivateBounds.Valid risk ∧ Portfolio.valid x = true from
    ⟨fun ok => ⟨needed ok,ok⟩,And.right⟩) (fun _ _ (h : Result s _ r x) => h)
  apply gate.seq
  rintro _ ok rfl
  exact CollectRow.checked (source im small ok)

theorem selected {rt : CashAccounts.Runtime} {now : RiskWire.Clock} {domain : CashAccounts.Key}
    {xs : List Raw} {keys : RiskWire.Keys} {x : Row} (im : Images s p a r m risk) (small : i < 16)
    (find : RiskWire.lookup xs keys.risk = some risk)
    (load : RiskWire.load rt now domain xs keys (RiskWire.marketAt m i) (RiskWire.readLeg m i) = some x) :
    FundSpec.Spec s (step (slot p i) a r) (Portfolio.valid x = true) (fun t => Result s t r x) := by
  rw [CollectRates.selected find load]
  exact checked im small

end Program.CollectSerialized
