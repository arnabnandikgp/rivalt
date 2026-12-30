import ObserveSetup
import OwnerPair

namespace Program.SetupDispatch
open LeanSVM LeanSVM.Verify

variable {s : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

theorem advance {α β : Type} {op : SolanaM α} {v : α} (f : α → SolanaM β)
    (ok : op s = .ok v s) : (op >>= f) s = f v s := by
  simp only [Bind.bind,SolanaM.bind,ok]

def choose (input n msg len tag : Ptr) : SolanaM Unit :=
  if tag == 0xec7b641c75a80439 then
    ObserveSetup.risk input n msg len (msg+len)
  else if tag == 0xe82dfe6548ec11f2 then
    ObserveSetup.funding input n msg len (msg+len)
  else ObserveWire.entry input

theorem route (wire : ValidSerializedInput s p xs len) (wide : 8 ≤ len) :
    ObserveSetup.entry p s = choose p (UInt64.ofNat xs.length) (OwnerPair.message p xs) len
      (s.readU64 (OwnerPair.message p xs)) s := by
  have first : Input.firstAccount p = accPtr p xs 0 := by
    unfold accPtr Input.firstAccount
    have offset : accOffsetNat xs 0 = 0 := by cases xs <;> rfl
    rw [offset]
    exact (UInt64.add_zero _).symm
  have after : Input.skipAccounts (accPtr p xs 0) (UInt64.ofNat xs.length) s =
      .ok (afterAccsPtr p xs) s := by simpa using wire.skipAccounts_valid 0 (Nat.zero_le _)
  have num : Input.numAccounts p s = .ok (UInt64.ofNat xs.length) s := by
    simp only [Input.numAccounts,rawLoadU64,wire.numAccsEq]
  have size : rawLoadU64 (afterAccsPtr p xs) s = .ok len s := by
    simp only [rawLoadU64,wire.ixLenEq]
  have allow : SolanaM.require (len >= 8) Err.invalidInstructionData s = .ok () s := by
    simp only [SolanaM.require,ge_iff_le,decide_eq_true wide,ite_true,SolanaM.pure]
  have read : rawLoadU64 (afterAccsPtr p xs+8) s =
      .ok (s.readU64 (OwnerPair.message p xs)) s := rfl
  unfold ObserveSetup.entry
  rw [advance _ num,first,advance _ after,advance _ size,advance _ allow]
  rw [advance _ read]
  rfl

end Program.SetupDispatch
