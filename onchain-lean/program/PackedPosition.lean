import PackedPayment
import OwnerPosition

namespace Program.PackedPosition
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (live)
open AccountView (keyPtr dataPtr)
open GovernInput (keyAfter below)
open OwnerScratch (keepInput)
open GovernCheck (Spec)
variable {s t : SvmState} {m pos pid : Ptr} {a b c : Row} {k : Key} {len : Ptr}

def address (m pos pid : Ptr) : SolanaM Unit := do
  let a := dataPtr pos
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  Owner.seed buf 0 (buf+80) 3
  Owner.seed buf 16 (keyPtr m) 32
  Owner.seed buf 32 (a+53) 4
  Owner.seed buf 48 (a+42) 2
  Owner.seed buf 64 (a+9) 1
  MakerAddress.verify pos pid buf 5 88

def active (m pos : Ptr) : SolanaM Unit := do
  let a := dataPtr pos
  requireKeyEq (a+10) (keyPtr m) 6005
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 44) == 0) 6005

abbrev linked (b c : Row) :=
  key c.raw 10 = b.raw.account.key ∧ byte c.raw 8 = 7 ∧ byte c.raw 44 = 0

theorem parts : PackedStart.position m pos pid =
    (address m pos pid >>= fun _ => active m pos) := by
  simp only [PackedStart.position,address,active,MakerAddress.verify,GovernRole.assoc]

theorem keyCheck (ip : Address.Stored s (keyPtr pos) k) (room : 120 ≤ s.stackSp.toNat) :
    Spec s (address m pos pid s) 120 (OwnerPosition.key s m pos pid = some k) := by
  obtain ⟨pre,fit⟩ := OwnerPosition.setup s m pos room
  have size : (s.stackSp-120).toNat+120 = s.stackSp.toNat := by
    rw [u64_sub_toNat_noWrap (by exact room),show (120:Ptr).toNat = 120 by rfl];omega
  exact MakerAddress.derived (pid := pid) (n := 5) (off := 88) ip pre fit size rfl

theorem live (ma : Address.Stored s (keyPtr m) b.raw.account.key)
    (bytes : BytesAt s (dataPtr pos) c.raw.data) (len : c.raw.data.length = 157) :
    active m pos s = .ok () t ↔ linked b c ∧ t = s := by
  have k : readPubkey s (dataPtr pos+10) = readPubkey s (keyPtr m) ↔
      key c.raw 10 = b.raw.account.key :=
    AccountImage.keyEq (AccountImage.asKey bytes 10 (by omega)) ma.bytes.data
  have ver : s.mem (dataPtr pos+8) = byte c.raw 8 := AccountImage.asByte bytes 8 (by omega)
  have openPos : s.mem (dataPtr pos+44) = byte c.raw 44 := AccountImage.asByte bytes 44 (by omega)
  simp [active,linked,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,loadU8_ok_iff,
    ver,openPos,k,and_assoc]

theorem check (ma : Address.Stored s (keyPtr m) b.raw.account.key)
    (ip : Address.Stored s (keyPtr pos) c.raw.account.key)
    (bytes : BytesAt s (dataPtr pos) c.raw.data) (len : c.raw.data.length = 157)
    (high : s.stackSp.toNat ≤ (dataPtr pos).toNat) (room : 120 ≤ s.stackSp.toNat) :
    Spec s (PackedStart.position m pos pid s) 120
      (OwnerPosition.key s m pos pid = some c.raw.account.key ∧ linked b c) := by
  rw [parts]
  refine GovernCheck.combine (b := 0) (keyCheck ip room) ?_
  intro t _ f
  exact GovernCheck.asSpec fun _ => live (keyAfter ma f) (keepInput bytes high (below f)) len

end Program.PackedPosition
