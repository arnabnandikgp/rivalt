import FirmRoute

namespace Program.FirmBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 128 < s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  program : BankWire.program s p xs len = e.clearing
  slot : s.slot = e.slot
  time : s.unixTimestamp = e.time
  lookup : xs.length = 2 → BankOriginal.Unique xs → (row s p xs 1).data.length = 1750 →
    FirmLookup.result s (accPtr p xs 1) (OwnerPair.program p xs len) = e.address (seeds (row s p xs 1))

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (move : Bool) :=
  FirmRule.authorized e (row s p xs 0) (row s p xs 1) = true ∧ FirmRule.width move ≤ len.toNat

theorem last (len count : Ptr) (move : Bool) (s t : SvmState) :
    (SolanaM.require (len >= (if move then 24 else 16)) Err.invalidInstructionData >>= fun _ =>
      SolanaM.require (count == 2) 6000) s = .ok () t ↔
      (FirmRule.width move ≤ len.toNat ∧ count.toNat = 2) ∧ t = s := by
  cases move <;> simp [FirmRule.width,bind_ok_iff,require_ok_iff,UInt64.le_iff_toNat_le,
    ← UInt64.toNat_inj,and_assoc]

variable (h : Context s p xs len e keys)
include h

theorem table (orig : BankOriginal.Unique xs) : BankTable.Table s p xs len :=
  ⟨h.input.wire,h.input.low,orig⟩

theorem original (ok : gate p len xs move s = .ok () t) :
    xs.length = 2 ∧ BankOriginal.Unique xs := by
  obtain ⟨n,mark⟩ := FirmGate.marker ok
  rw [MakerRoute.countEq h.input.wire] at n
  refine ⟨n,?_⟩
  intro i hi
  match i with
  | 0 =>
    cases d : (descriptor xs 0).isDup
    · rfl
    obtain ⟨j,lt,_⟩ := (h.serial.repeated _ hi).mp d
    omega
  | 1 => exact BankDescriptor.original h.input hi (BankObserved.initial _) mark
  | i+2 => omega

theorem spec (two : xs.length = 2) (orig : BankOriginal.Unique xs) (move : Bool) :
    Spec s (gate p len xs move s) 88 (Prepared s p xs len e move) := by
  have tab := table h orig
  have signer := BankTable.slot (i := 0) tab (by omega)
  have acct := BankTable.slot (i := 1) tab (by omega)
  have im : MakerHeader.Image s (accPtr p xs 1) (row s p xs 1) :=
    ⟨acct.info,Nat.le_trans h.input.low acct.high,acct.data,by
      rw [row,BankTable.size];exact UInt64.toNat_lt _⟩
  have id : Address.Stored s (OwnerPair.program p xs len) e.clearing := by
    rw [← h.program]
    exact (BankLayout.instruction h.input.wire h.input.low).2.2
  have auth (t : SvmState) : requireSigner (accPtr p xs 0) Err.missingRequiredSignature s =
      .ok () t ↔ (row s p xs 0).signer = true ∧ t = s := by
    rw [requireSigner_ok_iff,signer.signer]
  have step := FirmGate.check (e := e) im id acct.writable (by have := h.room;omega) (h.lookup two orig)
  apply GovernCheck.change (GovernCheck.before auth (combine step
    (fun _ _ _ => asSpec (last len (UInt64.ofNat xs.length) move _))))
  rw [MakerRoute.countEq h.input.wire,two]
  simp only [Prepared,FirmGate.checked,and_true,and_assoc]

theorem entered (ok : gate p len xs move s = .ok () t) :
    xs.length = 2 ∧ BankOriginal.Unique xs ∧ Prepared s p xs len e move ∧ Frame s t 88 := by
  obtain ⟨two,orig⟩ := original h ok
  have pass := spec h two orig move
  exact ⟨two,orig,pass.iff.mp ⟨t,ok⟩,pass.frame t ok⟩

end Program.FirmBank
