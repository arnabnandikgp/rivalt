import PlacementIndividualOutputHeader
import BankReleaseRecord

namespace Program.PlacementIndividualOutputIntent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts
open Governance (field)
open PlaceLayout (header placed intent)
open PlacementSiblingFields (left right headerSize)
open PlacementSiblingRow (slice)
open MakerInitRule (part)
open PlacementIndividualOutput (image)
open PlacementIndividualOutputHeader (row identity)
open IndividualRead (count terms Codec)
open PlaceShape (rows bit)

variable {msg : Bytes} {margin financial signer : Key} {risk : Ptr} {old : Raw} {j n : Nat}

theorem bitAt (fit : j < msg.length) : UInt8.ofNat (Wire.read msg j 1) = bit msg j := by
  rw [Wire.read,List.drop_eq_getElem_cons fit,bit,List.getElem?_eq_getElem fit]
  change UInt8.ofNat (msg[j].toNat + 256 * 0) = msg[j]
  rw [Nat.mul_zero,Nat.add_zero,UInt8.ofNat_toNat]

variable (fmt : PlaceShape.Format msg false)
include fmt

theorem size : (intent msg).length = 87 + rows msg*44 := by
  have width : 144+rows msg*44+8 ≤ msg.length := fmt.2.2
  simp only [intent,List.length_append,part,List.length_take,List.length_drop]
  omega

theorem read (fit : j+n ≤ 87+rows msg*44) :
    Wire.read (row old msg margin financial signer risk).data (114+j) n =
      Wire.read (intent msg) j n := by
  simp only [row,image,PlaceSaved.stored,placed,List.append_assoc]
  rw [right headerSize,left (by rw [size fmt];exact fit)]

theorem candidates : count (row old msg margin financial signer risk) = rows msg := by
  have len := PlaceShape.fits fmt
  rw [count,show 197 = 114+83 by rfl,read fmt (by omega),intent,show 83 = 67+16 by rfl,
    right (k:=67) (by simp only [List.length_append,part,List.length_take,List.length_drop];omega),
    slice _ _ _ _ _ (by omega)]
  rfl

theorem offset : terms (row old msg margin financial signer risk) = 201+rows msg*44 := by
  rw [terms,candidates fmt]

theorem market : Wire.read (row old msg margin financial signer risk).data 148 4 =
    Wire.read msg 63 4 := by
  have len := PlaceShape.fits fmt
  rw [show 148 = 114+34 by rfl,read fmt (by omega),intent,List.append_assoc,
    List.append_assoc _ (part msg 8 20),List.append_assoc _ (part msg 61 7),
    show 34 = 32+2 by rfl,right (k:=32) (by rw [part,List.length_take,List.length_drop];omega),
    left (by rw [part,List.length_take,List.length_drop];omega),slice _ _ _ _ _ (by decide)]

theorem side : byte (row old msg margin financial signer risk) 152 = bit msg 67 := by
  have len := PlaceShape.fits fmt
  rw [byte,show 152 = 114+38 by rfl,read fmt (by omega),intent,List.append_assoc,
    List.append_assoc _ (part msg 8 20),List.append_assoc _ (part msg 61 7),
    show 38 = 32+6 by rfl,right (k:=32) (by rw [part,List.length_take,List.length_drop];omega),
    left (by rw [part,List.length_take,List.length_drop];omega),slice _ _ _ _ _ (by decide)]
  exact bitAt (by omega)

theorem flag (small : j < 3) : byte (row old msg margin financial signer risk) (153+j) =
    bit msg (8+j) := by
  have len := PlaceShape.fits fmt
  rw [byte,show 153+j = 114+(39+j) by omega,read fmt (by omega),intent,List.append_assoc,
    List.append_assoc _ (part msg 8 20),
    right (k:=39) (by simp only [List.length_append,part,List.length_take,List.length_drop];omega),
    left (by rw [part,List.length_take,List.length_drop];omega),slice _ _ _ _ _ (by omega),bitAt (by omega)]

theorem codec (policy : PlaceTerms.Policy msg) :
    Codec (row old msg margin financial signer risk) := by
  obtain ⟨u,v,w,z⟩ := fmt.2.1
  refine ⟨(identity ..).tag,?_,?_,?_,?_,?_⟩
  · rw [side fmt];exact z
  · rw [show 153 = 153+0 by rfl,flag fmt (by decide)];exact u
  · rw [show 154 = 153+1 by rfl,flag fmt (by decide)];exact v
  · rw [show 155 = 153+2 by rfl,flag fmt (by decide)];exact w
  · rw [candidates fmt];exact (PlaceLayout.count policy).2

theorem identified {rt : StartRule.Runtime} (policy : PlaceTerms.Policy msg)
    (len : old.data.length = 390) (valid : IndividualIdentity.Identified rt margin old) :
    IndividualIdentity.Identified rt margin (row old msg margin financial signer risk) := by
  let dst := row old msg margin financial signer risk
  have id := identity old msg margin financial signer risk
  have size : dst.data.length = 390 := PlacementIndividualOutput.length len fmt policy ..
  have same : field dst 42 8 = field old 42 8 := by
    rw [(BankReleaseRecord.eight dst 42 (by omega)).1,
      (BankReleaseRecord.eight old 42 (by omega)).1,id.id]
  refine ⟨codec fmt policy,id.owner,id.ver,?_⟩
  change rt.find (IndividualIdentity.seeds margin dst) = some (old.account.key,byte dst 9)
  rw [IndividualIdentity.seeds,same,id.bump]
  exact valid.2.2.2

end Program.PlacementIndividualOutputIntent
