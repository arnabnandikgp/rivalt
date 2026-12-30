import LaneCashEntry

namespace Program.LaneCashPartial
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open BankWithdrawalTable (segment)
open GovernInput (Frame)
open BankTable (record)
open LaneCashFixed (Fixed)
variable {s t : SvmState} {a : Accounts} {p len pid b d o rec ma pos lane : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i n used : Nat} {x : Raw} {e : FirmRule.Env}

theorem head (ok : LaneCashFixedGuard.first o d ma lane pos rec pid s = .ok () t) :
    s.mem d = ABI.nonDupMarker ∧ s.mem ma = ABI.nonDupMarker ∧
    s.mem lane = ABI.nonDupMarker ∧ s.mem pos = ABI.nonDupMarker ∧
    s.mem rec = ABI.nonDupMarker ∧ t = s := by
  simp only [LaneCashFixedGuard.first,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,
    requireNonDup_ok_iff,requireKeyEq_ok_iff] at ok
  grind only

theorem keyList (canonical : BankAlias.Canonical xs keys) (many : 9 ≤ xs.length)
    (fixed : Fixed xs) (last : i+n ≤ 9) :
    ((segment s p xs i n).map (·.account.key)).Nodup := by
  induction n generalizing i with
  | zero => simp [segment]
  | succ n ih =>
    rw [segment,List.range'_succ,List.map_cons,List.map_cons,List.nodup_cons]
    refine ⟨?_,ih (i:=i+1) (by omega)⟩
    intro mem
    obtain ⟨x,hx,eq⟩ := List.mem_map.mp mem
    obtain ⟨j,hj,rfl⟩ := List.mem_map.mp hx
    obtain ⟨k,hk,rfl⟩ := List.mem_range'.mp hj
    simp only [Nat.one_mul] at eq
    have a := canonical.named i (by omega) (fixed _ (by omega))
    have b := canonical.named (i+1+k) (by omega) (fixed _ (by omega))
    have dup := (canonical.repeated (i+1+k) (by omega)).mpr
      ⟨i,by omega,a.symm.trans (eq.symm.trans b)⟩
    rw [fixed _ (by omega)] at dup
    contradiction

structure Six (s : SvmState) (p len pid : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) : Prop where
  wire : BankObserved.Input s p xs len
  many : 9 ≤ xs.length
  fixed : LaneEndUnique.Fixed xs
  program : Address.Stored s pid e.clearing
  space : 824 ≤ s.stackSp.toNat

variable (h : Six s p len pid xs e)
include h

theorem imageAt (fr : Frame s t used) (hi : i < 6) :
    MakerHeader.Image t (accPtr p xs i) (record s p xs i) := by
  have many := h.many
  have im := (BankSlot.setup h.wire.wire h.wire.low (BankTable.member (i:=i) (by omega))
    (h.fixed _ hi)).1
  exact MakerHeader.later ⟨im.info,Nat.le_trans h.wire.low im.high,im.data,
    by rw [BankTable.size];exact UInt64.toNat_lt _⟩ fr

theorem writableAt (fr : Frame s t used) (hi : i < 6) :
    t.readU8 (accPtr p xs i+ABI.accIsWritableOffset) ≠ 0 ↔
      (record s p xs i).account.writable = true := by
  have many := h.many
  have im := (BankSlot.setup h.wire.wire h.wire.low (BankTable.member (i:=i) (by omega))
    (h.fixed _ hi)).1
  rw [SvmState.readU8,fr.keep _ im.flag]
  exact im.writable

end Program.LaneCashPartial
