import BankReleaseKeys
import BankActiveScratch

namespace Program.BankReleaseScratch
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire OwnerScratch
variable {q pid d o pos rec : Ptr}

theorem position (room : 120 ≤ s.stackSp.toNat) (ok : Owner.requirePosition o q pid s = .ok () t) :
    Checked s q pid 157 ∧ Frame s t 120 := by
  obtain ⟨head,addr⟩ := OwnerPosition.accepted _ _ _ _ _ ok
  obtain ⟨f,quiet⟩ := OwnerPosition.kept room addr
  refine ⟨⟨head.1,head.2.2.1,head.2.2.2.1⟩,?_,f.keep,quiet⟩
  rw [f.sp,u64_sub_toNat_noWrap (by exact room),show (120:Ptr).toNat = 120 by rfl]
  omega

theorem layoutFrame (room : 96 ≤ s.stackSp.toNat) (ok : Register.layout q pid s = .ok () t) :
    Checked s q pid 64 ∧ Frame s t 96 := by
  have parts : Register.layout q pid = (do
      Govern.record q pid 64 0xd6f0d82b7c842afb 6021
      RegisterLookup.layoutKey q pid) := rfl
  rw [parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,head,key⟩ := ok
  obtain ⟨checked,rfl⟩ := BankObserved.header head
  exact ⟨checked,BankActiveScratch.layoutKeyFrame room key⟩

def execKey (pos rec pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (AccountView.keyPtr pos) 32
  Owner.seed buf 32 (AccountView.dataPtr rec+9) 1
  Govern.checkAddress rec pid buf 3 (buf+56)

def execArgs (s : SvmState) (pos rec : Ptr) :=
  let buf := s.stackSp-88
  let a := {s with stackSp := buf}
  let b := pair (a.writeU32 (buf+48) 0x63657865) buf 0 (buf+48) 4
  let c := pair b buf 16 (AccountView.keyPtr pos) 32
  pair c buf 32 (AccountView.dataPtr rec+9) 1

theorem execSetup (room : 88 ≤ s.stackSp.toNat) (pos rec : Ptr) :
    let buf := s.stackSp-88
    buf.toNat+88 = s.stackSp.toNat ∧ Below s (execArgs s pos rec) buf ∧
      traceOf (execArgs s pos rec) = traceOf s := by
  let buf := s.stackSp-88
  have top : buf.toNat+88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (88:Ptr).toNat = 88 by rfl];omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := RegisterLookup.writeFour start 48 0x63657865 (by change buf.toNat+48+4 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.keyPtr pos) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr rec+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (execArgs s pos rec) = traceOf s := by
    simp only [execArgs,pairTrace,RegisterLookup.fourTrace];rfl
  exact ⟨top,f2,quiet⟩

theorem execFrame (room : 88 ≤ s.stackSp.toNat)
    (ok : execKey pos rec pid s = .ok () t) : Frame s t 88 := by
  obtain ⟨top,f2,quiet⟩ := execSetup room pos rec
  exact BankScratch.finish (q := rec) (pid := pid) (count := 3) (off := 56)
    f2 top (by decide) quiet ok

end Program.BankReleaseScratch
