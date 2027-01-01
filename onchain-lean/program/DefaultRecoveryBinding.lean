import DefaultRecoverySigned
import DefaultPendingBinding

namespace Program.DefaultRecoveryBinding
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open DefaultPendingBinding (extract)

structure Entered (a risk : Raw) : Prop where
  unchanged : a.data.take 213 = risk.data.take 213
  status : byte a 213 = 2
  revision : (word a 214).toNat = (word risk 214).toNat+1
  epoch : word a 222 = word risk 222
  sequence : (word a 230).toNat = (word risk 230).toNat+1
  cross : field a 238 4 = field risk 238 4
  isolated : byte a 242 = byte risk 242
  suffix : a.data.drop 243 = risk.data.drop 243

theorem advanced {a : Raw} {i n : Nat} (part : field a i 8 = encode 8 n) (limit : n < 2^64) :
    (word a i).toNat = n := by
  have eq : Wire.read a.data i 8 = n := (congrArg Wire.decode part).trans (roundTrip 8 n limit)
  simp only [word,eq,UInt64.toNat_ofNat',Nat.mod_eq_of_lt limit]

theorem entered (risk : Raw) (len : 243 ≤ risk.data.length) (ok : room risk) :
    Entered {risk with data := updated risk} risk := by
  let a := {risk with data := updated risk}
  have eq : a.data.drop 0 = updated risk := rfl
  unfold updated sequence revision at eq
  simp only [List.append_assoc] at eq
  obtain ⟨untouched,step⟩ := extract eq (show (risk.data.take 213).length = 213 by simp;omega)
  obtain ⟨flag,step⟩ := extract step (show ([2] : Bytes).length = 1 by rfl)
  obtain ⟨rev,step⟩ := extract step (width ..)
  obtain ⟨epoch,step⟩ := extract step (show (field risk 222 8).length = 8 by simp [field];omega)
  obtain ⟨seq,tail⟩ := extract step (width ..)
  have same : a.data.drop 238 = risk.data.drop 238 := tail
  refine ⟨untouched,?_,advanced rev ok.1,?_,advanced seq ok.2,?_,?_,?_⟩
  · change UInt8.ofNat (decode ((a.data.drop 213).take 1)) = 2
    rw [show (a.data.drop 213).take 1 = [2] from flag]
    rfl
  · exact congrArg (fun x => UInt64.ofNat (decode x)) epoch
  · exact congrArg (List.take 4) same
  · exact congrArg (fun x => UInt8.ofNat (decode (x.take 1)))
      (show a.data.drop 242 = risk.data.drop 242 from by
        simpa only [List.drop_drop] using congrArg (List.drop 4) same)
  · exact (show a.data.drop 243 = risk.data.drop 243 from by
      simpa only [List.drop_drop] using congrArg (List.drop 5) same)

end Program.DefaultRecoveryBinding
