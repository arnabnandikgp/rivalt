import MakerInitPrice
import FundBuffer

namespace Program.MakerInitEvent
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open Governance (asBytes)

def body (b : Raw) (data : Bytes) : Bytes :=
  encode 8 (0x0c7794cad156a32d : Ptr).toNat ++ [1] ++ asBytes b.account.key ++
    part data 42 96 ++ part data 10 32 ++ part data 182 8 ++ part data 142 40 ++ part data 190 429

theorem fields (h k m id updater shape : Bytes)
    (lh : h.length = 10) (lk : k.length = 32) (lm : m.length = 96)
    (ld : id.length = 4) (lu : updater.length = 40) (ls : shape.length = 429) :
    let row := h ++ k ++ m ++ id ++ updater ++ encode 8 1 ++ shape
    part row 42 96 = m ∧ part row 10 32 = k ∧ part row 182 8 = encode 8 1 ∧
    part row 142 40 = updater ∧ part row 190 429 = shape := by
  dsimp only
  have a : (h ++ k).length = 42 := by rw [List.length_append,lh,lk]
  have d : (h ++ k ++ m ++ id).length = 142 := by
    rw [List.length_append,List.length_append,a,lm,ld]
  have e : (h ++ k ++ m ++ id ++ updater).length = 182 := by rw [List.length_append,d,lu]
  have f : (h ++ k ++ m ++ id ++ updater ++ encode 8 1).length = 190 := by
    rw [List.length_append,e,width]
  unfold part
  refine ⟨?_,?_,?_,?_,?_⟩
  · rw [List.append_assoc _ _ shape,List.append_assoc _ updater,List.append_assoc _ id,
      List.append_assoc _ m,List.drop_left' a,List.take_left' lm]
  · simp only [List.append_assoc]
    rw [List.drop_left' lh,List.take_left' lk]
  · rw [List.append_assoc _ _ shape,List.drop_left' e,List.take_left' (width ..)]
  · rw [List.append_assoc _ _ shape,List.append_assoc _ updater,List.drop_left' d,List.take_left' lu]
  · rw [List.drop_left' f,← ls,List.take_length]

theorem payload (who b : Raw) (bb : UInt8) (size : 577 ≤ msg.length) :
    body b (bookData who msg bb) = configured who b msg := by
  have h := fields (bookTag ++ [1,bb]) (asBytes who.account.key)
    (part msg 40 64 ++ part msg 8 32) (part msg 104 4) (part msg 537 40) (part msg 108 429)
    rfl (width ..) (by simp [part];omega) (by simp [part];omega)
    (by simp [part];omega) (by simp [part];omega)
  obtain ⟨m,k,e,u,sh⟩ := h
  unfold body bookData
  rw [List.append_assoc _ (part msg 40 64) (part msg 8 32),m,k,e,u,sh]
  rw [← List.append_assoc _ (part msg 40 64)]
  rfl

end Program.MakerInitEvent
