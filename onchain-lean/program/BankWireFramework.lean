import BankWireWrongCode

namespace Program.BankWireFramework
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

variable {x y id code : Ptr}

def record (s : SvmState) (x y id width kind offset : Ptr) : Option Ptr :=
  let m := AccountView.dataPtr y
  if s.mem y ≠ ABI.nonDupMarker then some 2040
  else if s.readU8 (y+ABI.accIsWritableOffset) = 0 then some 2000
  else if readPubkey s (AccountView.ownerPtr y) ≠ readPubkey s id then some Err.illegalOwner
  else if s.readU64 (y+ABI.accDataLenOffset) ≠ width then some Err.invalidAccountData
  else if s.readU64 m ≠ kind then some Err.invalidAccountData
  else if readPubkey s (m+offset) ≠ readPubkey s (AccountView.keyPtr x) then some Err.invalidSeeds
  else none

def inspect (x y id width kind offset : Ptr) : SolanaM Unit := do
  requireNonDup y 2040
  requireWritable y 2000
  requireKeyEq (AccountView.ownerPtr y) id Err.illegalOwner
  Owner.check ((← AccountView.dataLen y) == width)
  let m := AccountView.dataPtr y
  Owner.check ((← loadU64 m 0) == kind)
  requireKeyEq (m+offset) (AccountView.keyPtr x) Err.invalidSeeds

theorem result (s : SvmState) (x y id width kind offset : Ptr) :
    inspect x y id width kind offset s =
      match record s x y id width kind offset with
      | none => .ok () s
      | some e => .err e s := by
  have test (u v : Ptr) (s : SvmState) : pubkeyEq u v s = .ok (decide (readPubkey s u = readPubkey s v)) s :=
    (pubkeyEq_ok_iff ..).mpr ⟨rfl,rfl⟩
  have dup (s : SvmState) : requireNonDup y 2040 s =
      SolanaM.require (s.mem y == ABI.nonDupMarker) 2040 s := rfl
  have writable (s : SvmState) : requireWritable y 2000 s =
      SolanaM.require (s.readU8 (y+ABI.accIsWritableOffset) != 0) 2000 s := rfl
  have guard (b : Bool) (e : Ptr) (s : SvmState) : SolanaM.require b e s =
      (if b then .ok () s else .err e s) := by cases b <;> rfl
  simp only [inspect,Bind.bind,SolanaM.bind,dup,writable,record,Owner.check,
    AccountView.dataLen,loadU64,rawLoadU64,UInt64.add_zero,requireKeyEq,test,guard,
    beq_iff_eq,bne_iff_ne,decide_eq_true_eq]
  by_cases m : s.mem y = ABI.nonDupMarker <;> simp [m]
  by_cases w : s.mem (y+ABI.accIsWritableOffset) = 0 <;> simp [w]
  by_cases key : readPubkey s (AccountView.ownerPtr y) = readPubkey s id <;> simp [key]
  by_cases sz : s.readU64 (y+ABI.accDataLenOffset) = width <;> simp [sz]
  by_cases tag : s.readU64 (AccountView.dataPtr y) = kind <;> simp [tag]
  by_cases addr : readPubkey s (AccountView.dataPtr y+offset) = readPubkey s (AccountView.keyPtr x) <;>
    simp [addr]

def problem (s : SvmState) (x y id : Ptr) : Option Ptr :=
  record s x y id 1698 0x30a1c450c38e1198 42

theorem header (s : SvmState) (x y id : Ptr) :
    OwnerWire.header x y id s =
      match problem s x y id with
      | none => .ok () s
      | some e => .err e s :=
  result s x y id 1698 0x30a1c450c38e1198 42

theorem position (s : SvmState) (ma ip id : Ptr) :
    OwnerPosition.header ma ip id s =
      match record s ma ip id 157 0x3e53b672c047a967 10 with
      | none => .ok () s
      | some e => .err e s :=
  result s ma ip id 157 0x3e53b672c047a967 10

def firstError (s : SvmState) (x y id : Ptr) : Option Ptr :=
  if s.mem x ≠ ABI.nonDupMarker then some Err.invalidAccountData
  else if s.readU8 (x+ABI.accIsSignerOffset) = 0 then some Err.missingRequiredSignature
  else problem s x y id

theorem early (tail : Unit → SolanaM Unit)
    (failed : firstError s x y id = some code) :
    (do
      requireNonDup x
      requireSigner x
      OwnerWire.authorize x y id
      tail ()) s = .err code s := by
  have dup : requireNonDup x Err.invalidAccountData s =
      SolanaM.require (s.mem x == ABI.nonDupMarker) Err.invalidAccountData s := rfl
  have sign : requireSigner x Err.missingRequiredSignature s =
      SolanaM.require (s.readU8 (x+ABI.accIsSignerOffset) != 0) Err.missingRequiredSignature s := rfl
  unfold firstError at failed
  by_cases orig : s.mem x = ABI.nonDupMarker
  · have first := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨orig,rfl⟩
    by_cases missing : s.readU8 (x+ABI.accIsSignerOffset) = 0
    · rw [ite_eq_right (fun ne => ne orig),ite_eq_left missing] at failed
      cases failed
      simp only [Bind.bind,SolanaM.bind,first,sign,missing,bne_self_eq_false]
      rfl
    have passed := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨missing,rfl⟩
    rw [ite_eq_right (fun ne => ne orig),ite_eq_right missing] at failed
    simp only [Bind.bind,SolanaM.bind,first,passed,OwnerWire.authorize,header,failed]
  rw [ite_eq_left orig] at failed
  cases failed
  simp only [Bind.bind,SolanaM.bind,dup,beq_eq_false_iff_ne.mpr orig]
  rfl

theorem pair (msg width : Ptr) (failed : firstError s x y id = some code) :
    OwnerWire.pair x y id msg width s = .err code s :=
  early (fun _ => do
    SolanaM.require (width != 0) Err.invalidInstructionData
    OwnerPair.select (AccountView.dataPtr y) msg width) failed

theorem extra (full : Bool) (failed : firstError s x y id = some code) :
    OwnerWire.extra x y id full s = .err code s :=
  early (fun _ => do
    SolanaM.require full Err.invalidInstructionData
    SolanaM.fail 6000) failed

theorem retirement {xs : List SerializedAccSpec} (valid : ValidSerializedInput s p xs len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (size : 8 ≤ len) (tag : (BankWire.message s p xs len).take 8 = OwnerRetire.closeTag)
    (error : (if xs.length < 2 then some Err.notEnoughAccountKeys
      else firstError s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)) = some code) :
    OwnerWire.entry p s = .err code s := by
  split at error
  · rename_i short
    cases error
    exact BankWirePair.other valid short
  rename_i enough
  by_cases count : xs.length = 2
  · obtain ⟨a,d,rfl⟩ := BankOwner.two count
    rw [BankWirePair.close valid low size tag]
    exact pair _ _ error
  rw [BankWireExtra.route valid (by omega) size (.inl tag)]
  exact extra _ error

end Program.BankWireFramework
