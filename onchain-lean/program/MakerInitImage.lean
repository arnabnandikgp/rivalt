import MakerShapeWire

namespace Program.MakerInitImage
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape
variable {x y : Bytes} {k l d i count : Nat}

open MakerInitRule (part bookData priceData configured)
variable {who book : Raw} {bb pb : UInt8} {rt : MakerInitRule.Runtime}

def header (who : Raw) (ix : Bytes) (bump : UInt8) :=
  bookTag ++ [1,bump] ++ Governance.asBytes who.account.key ++ part ix 40 64 ++
    part ix 8 32 ++ part ix 104 4 ++ part ix 537 40 ++ encode 8 1

theorem prefixWidth (widthEq : 577 ≤ x.length) : (header who x bb).length = 190 := by
  simp [header,bookTag,Governance.asBytes,part,width]
  omega

theorem same (widthEq : 577 ≤ x.length) : MakerShapeWire.Same x (bookData who x bb) 108 190 := by
  change (x.drop 108).take 429 = ((header who x bb ++ part x 108 429).drop 190).take 429
  rw [List.drop_left' (prefixWidth widthEq)]
  simp [part,List.take_take]

theorem accepted (yes : MakerInitRule.terms rt x = true) :
    Valid (bookData who x bb) 190 := by
  simp only [MakerInitRule.terms,Bool.and_eq_true,decide_eq_true_eq,MakerShapeCheck.valid] at yes
  obtain ⟨⟨⟨⟨⟨⟨_,size⟩,_⟩,_⟩,_⟩,valid⟩,_⟩ := yes
  have length := (MakerInitRule.lengths size who who bb bb).1
  exact (MakerShapeWire.valid (same size) (by omega) (by omega)).mp valid

theorem limits (yes : MakerInitRule.terms rt x = true) (raw : Raw)
    (im : raw.data = bookData who x bb) : Limits raw :=
  MakerShape.limits (by rw [im];exact accepted yes)

theorem initialized (book : Raw) (pb : UInt8) :
    (priceData book pb).drop 42 = List.replicate 40 0 := by
  exact List.drop_left' (by simp [priceTag,Governance.asBytes,width])

theorem rent (rt : MakerInitRule.Runtime) (amount : Nat)
    (funded : MakerInitRule.rent rt 619 + MakerInitRule.rent rt 82 ≤ amount) :
    amount - (MakerInitRule.rent rt 619 + MakerInitRule.rent rt 82) +
      MakerInitRule.rent rt 619 + MakerInitRule.rent rt 82 = amount := by
  omega

end Program.MakerInitImage
