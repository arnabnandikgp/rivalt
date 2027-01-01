import PlacementIndividualOutputIntent

namespace Program.PlacementIndividualOutputBalance
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts
open PlaceLayout (header placed intent balances)
open PlacementSiblingFields (left right headerSize field held)
open PlacementIndividualOutput (image)
open PlacementIndividualOutputHeader (row)
open PlacementIndividualOutputIntent (offset size)
open IndividualRead (terms)
open PlaceShape (rows)
open PlaceBinding (generation)
open CrossApproval (revision)

variable {msg : Bytes} {margin financial signer : Key} {risk : Ptr} {old : Raw} {j n : Nat}

/-- The copied quantity and risk are both initial and remaining values.
The last word is the fee reserve included in held collateral. -/
structure Values (page : Raw) (msg : Bytes) (risk : Ptr) : Prop where
  gen : word page (terms page) = generation msg
  rev : word page (terms page+8) = revision msg+1
  initialQty : word page (terms page+16) = PlaceTerms.word msg 68
  initialRisk : word page (terms page+24) = risk
  qty : word page (terms page+32) = PlaceTerms.word msg 68
  cost : word page (terms page+40) = risk
  fee : word page (terms page+48) = PlaceTerms.word msg 84
  live : byte page (terms page+56) = 1

theorem initial (gen rev qty risk limit : Ptr) :
    let b := balances gen rev qty risk limit
    UInt64.ofNat (Wire.read b 0 8) = gen ∧
    UInt64.ofNat (Wire.read b 8 8) = rev ∧
    UInt64.ofNat (Wire.read b 16 8) = qty ∧
    UInt64.ofNat (Wire.read b 24 8) = risk ∧
    UInt64.ofNat (Wire.read b 32 8) = qty ∧ UInt8.ofNat (Wire.read b 56 1) = 1 := by
  dsimp only [balances]
  refine ⟨?_,?_,?_,?_,?_,?_⟩
  · simp only [List.append_assoc]
    exact field (a := []) rfl _ _
  · rw [List.append_assoc,List.append_assoc,List.append_assoc,List.append_assoc,List.append_assoc]
    exact field (by rw [width]) _ _
  · rw [List.append_assoc,List.append_assoc,List.append_assoc,List.append_assoc]
    exact field (by simp only [List.length_append,width]) _ _
  · rw [List.append_assoc,List.append_assoc,List.append_assoc]
    exact field (by simp only [List.length_append,width]) _ _
  · rw [List.append_assoc,List.append_assoc]
    exact field (by simp only [List.length_append,width]) _ _
  · rw [show 56 = 56+0 by rfl,right (k:=56) (by simp only [List.length_append,width])]
    rfl

theorem read (fmt : PlaceShape.Format msg false) (fit : j+n ≤ 57) :
    let dst := row old msg margin financial signer risk
    Wire.read dst.data (terms dst+j) n =
      Wire.read (balances (generation msg) (revision msg+1)
        (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84)) j n := by
  dsimp only
  rw [offset fmt]
  simp only [row,image,PlaceSaved.stored,placed]
  rw [List.append_assoc _ (balances ..),right (k:=201+rows msg*44)
    (by rw [List.length_append,headerSize,size fmt];omega),
    left (by simp only [balances,List.length_append,List.length_cons,List.length_nil,width];exact fit)]

theorem ofBytes {dst : Raw}
    (bytes : ∀ j n, j+n ≤ 57 → Wire.read dst.data (terms dst+j) n =
      Wire.read (balances (generation msg) (revision msg+1)
        (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84)) j n) :
    Values dst msg risk := by
  let bs := balances (generation msg) (revision msg+1)
    (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84)
  have atWord (j : Nat) (small : j ≤ 48) :
      word dst (terms dst+j) = UInt64.ofNat (Wire.read bs j 8) := by
    rw [word,bytes j 8 (by omega)]
  obtain ⟨gen,rev,qty,r0,rem,live⟩ := initial (generation msg) (revision msg+1)
    (PlaceTerms.word msg 68) risk (PlaceTerms.word msg 84)
  obtain ⟨cost,fee⟩ := held (gen:=generation msg) (revision:=revision msg+1)
    (qty:=PlaceTerms.word msg 68) (risk:=risk) (limit:=PlaceTerms.word msg 84)
  refine ⟨(atWord 0 (by decide)).trans gen,(atWord 8 (by decide)).trans rev,
    (atWord 16 (by decide)).trans qty,(atWord 24 (by decide)).trans r0,
    (atWord 32 (by decide)).trans rem,(atWord 40 (by decide)).trans cost,
    (atWord 48 (by decide)).trans fee,?_⟩
  rw [byte,bytes 56 1 (by decide)]
  exact live

theorem values (fmt : PlaceShape.Format msg false) :
    Values (row old msg margin financial signer risk) msg risk :=
  ofBytes (fun _ _ fit => read fmt fit)

end Program.PlacementIndividualOutputBalance
