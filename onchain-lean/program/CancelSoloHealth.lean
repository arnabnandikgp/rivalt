import CancelSoloLookup

namespace Program.CancelSoloHealth
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (keyPtr dataPtr)
open CollectSequence (bind refused Addresses)
open CollectView (View Effect)
open CollectSelected (Found locate inspect)
open CollectRiskFind (Located)
open CollectTable (input)
open Portfolio (Row)
variable {s t u v w z : SvmState} {ctx a p risk buf : Ptr} {f : Found} {used : List Key}
    {price st : Raw}
open CancelSoloRule (Request Quote Site Eligible Trigger cash reserved mid row)
variable {r : Request}
open PlacementPreview (sound)
open PlacementArea (Space)
open CancelKeeperBalance (Balance)
open CancelHealth (exposed breach)
variable {x : Row} {amount total : Ptr}

theorem valid (q : Quote r st price)
    (good : Portfolio.validLeg (Venue.Release.leg r.position) = true) :
    ∀ y ∈ [row r price], sound y = true := by
  intro y mem
  obtain rfl := List.mem_singleton.mp mem
  exact PlacementPreview.soundIff.mpr ⟨good,(CollectRates.valid r.position price 0).mp q.rates⟩

theorem fields (data : BytesAt s p r.position.data) (size : r.position.data.length = 157)
    (high : 0x400000000 ≤ p.toNat) (q : Quote r st price) (snap : BytesAt s a price.data)
    (low : 0x400000000 ≤ a.toNat) (top : buf.toNat+96 ≤ 0x400000000) :
    CancelKeeperReads.Data s buf (p+53) a (row r price) := by
  have pos := data.fits
  have fits := snap.fits
  have width := q.width
  have addr : (p+53).toNat = p.toNat+53 := u64_add_ofNat_toNat_noWrap (k:=53) (by omega)
  refine ⟨⟨⟨by omega,by omega,by omega,by omega⟩,⟨BankReleaseWindow.leg data size,
    FundSigned.decode snap 181 (by omega)⟩,?_,?_⟩,?_⟩
  · have eq : RiskWire.signed price.data 135 16 = ActivateProof.pair (s.readU64 (a+135))
        (s.readU64 (a+143)) := ActivateBounds.signed snap 135 (by omega)
    have cap := ((CollectRates.price _ _).mpr ⟨eq ▸ q.rates.1,eq ▸ q.rates.2.1⟩).2.2
    simp only [CollectContribution.price,row,eq]
    exact PlacementCrossPosition.price _ _ cap
  · have init : (s.readU16 (a+177)).toNat = Wire.read price.data 177 2 :=
      OwnerRead.read16 snap 177 (by omega)
    simp only [row,init,Int.toNat_natCast]
  · have mm : (s.readU16 (a+179)).toNat = Wire.read price.data 179 2 :=
      OwnerRead.read16 snap 179 (by omega)
    simp only [row,mm,Int.toNat_natCast]

def test (buf p a amount total : Ptr) : SolanaM Unit := do
  let seen ← CancelKeeperRow.add buf (p+53) a false
  CancelKeeperRow.assess buf amount total true seen

/-- The single slot uses the maintenance rate, even when the adjacent
initial rate differs. Equality at the threshold requires exposure. -/
theorem eligible (d : CancelKeeperReads.Data s buf (p+53) a x)
    (level : s.stackSp.toNat ≤ buf.toNat) (space : 48 ≤ s.stackSp.toNat)
    (area : Space buf) (balance : Balance s buf amount.toNat [])
    (good : ∀ y ∈ [x], sound y = true) :
    (∃ t, test buf p a amount total s = .ok () t) ↔
      amount.toNat ≤ 10^15 ∧ total.toNat ≤ amount.toNat ∧ breach amount.toNat [x] := by
  obtain ⟨_,u,_,_,_,_,op,b⟩ := CancelKeeperAdd.passed d level space area balance good (by simp)
  have add : CancelKeeperRow.add buf (p+53) a false s = .ok (exposed [x]) u := op
  have gate := CancelKeeperGate.eligible (amount:=amount) (total:=total) (sorted:=true)
    area (xs:=[x]) b good (by simp)
  simp only [test,bind add,gate,CancelKeeperGate.valid,and_true,and_assoc]

end Program.CancelSoloHealth
