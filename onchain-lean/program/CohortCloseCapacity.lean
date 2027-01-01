import CohortCloseView

namespace Program.CohortCloseCapacity
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}

open OwnerScratch
open GovernCheck (Spec target asSpec combine)
open AdlPermitRule (address pda linked current)
open CohortCloseView (View)
open Governance (field)
variable {who : Key}

def capacityArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x706f74736b636162
  let t := t.writeU64 (buf+72) 0x7061635f
  let t := pair t buf 0 (buf+64) 12
  let t := pair t buf 16 (keyPtr q.ma) 32
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (dataPtr q.c+9) 1
  t

abbrev capacityLookup (s : SvmState) (q : Slots) :=
  target (capacityArgs s q) (s.stackSp-112) 4 q.pid 80

def capacityKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x706f74736b636162
  storeU64 buf 72 0x7061635f
  Owner.seed buf 0 (buf+64) 12
  Owner.seed buf 16 (keyPtr q.ma) 32
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (dataPtr q.c+9) 1
  MakerAddress.verify q.c q.pid buf 4 80

theorem capacityAddress (key : Address.Stored s (keyPtr q.c) who) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (capacityKey q s) 112 (capacityLookup s q = some who) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (112:Ptr).toNat = 112 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 64 0x706f74736b636162
    (by change buf.toNat+64+8 ≤ _;omega)
  have step2 := writeWord step1 72 0x7061635f
    (by change buf.toNat+72+8 ≤ _;omega)
  have step3 := writePair step2 0 (buf+64) 12
    (by change buf.toNat+0+16 ≤ _;omega)
  have step5 := writePair step3 16 (keyPtr q.ma) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step6 := writePair step5 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step7 := writePair step6 48 (dataPtr q.c+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (capacityArgs s q) = traceOf s := by
    simp only [capacityArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=80) key step7
    (by change buf.toNat+80+32 ≤ _;omega) top quiet

def inspect (q : Slots) : SolanaM Unit := do
  requireKeyEq (dataPtr q.c+10) (keyPtr q.ma) 6005
  requireKeyEq (dataPtr q.c+42) (keyPtr q.ip) 6005
  SolanaM.require ((← loadU8 (dataPtr q.c) 8) == 7 && (← loadU8 (dataPtr q.c) 118) == 1 &&
    (← loadU32 (dataPtr q.c) 74) == (← loadU32 (dataPtr q.m) 42)) 6005

abbrev allowed (b : Bundle) :=
  linked b.c b.ma 10 ∧ linked b.c b.ip 42 ∧ current b.c ∧
    byte b.c.raw 118 = 1 ∧ field b.c.raw 74 4 = b.market

theorem fields (im : View s q msg b) (hd : header rt b) (t : SvmState) :
    inspect q s = .ok () t ↔ allowed b ∧ t = s := by
  have sz : 127 ≤ b.c.raw.data.length := hd.2.2.2.2.2.2.2.2.2.2.2.2.1
  have lk10 : AccountImage.KeyAt s (dataPtr q.c+10) (key b.c.raw 10) :=
    AccountImage.asKey im.capacity.bytes 10 (by omega)
  have lk42 : AccountImage.KeyAt s (dataPtr q.c+42) (key b.c.raw 42) :=
    AccountImage.asKey im.capacity.bytes 42 (by omega)
  have v8 : s.mem (dataPtr q.c+8) = byte b.c.raw 8 :=
    AccountImage.asByte im.capacity.bytes 8 (by omega)
  have v118 : s.mem (dataPtr q.c+118) = byte b.c.raw 118 :=
    AccountImage.asByte im.capacity.bytes 118 (by omega)
  have idEq : s.readU32 (dataPtr q.c+74) = s.readU32 (dataPtr q.m+42) ↔
      field b.c.raw 74 4 = b.market := AdlPermitFields.markets (x:=b.c.raw) (y:=b.m.raw) 74
    im.capacity.bytes im.data.m.bytes (by omega) (CohortCloseView.width hd).m
  have ma : AccountImage.KeyAt s (keyPtr q.ma) b.ma.raw.account.key := im.data.ma.key.bytes.data
  have ip : AccountImage.KeyAt s (keyPtr q.ip) b.ip.raw.account.key := im.data.ip.key.bytes.data
  simp [inspect,allowed,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,idEq,
    AccountImage.keyEq lk10 ma,AccountImage.keyEq lk42 ip,v8,v118,and_assoc]
  <;> grind

abbrev check (q : Slots) := CohortCloseAccounts.capacity q.m q.ma q.ip q.c q.pid

theorem checked (im : View s q msg b) (hd : header rt b) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (check q s) 112 (capacityLookup s q = some b.c.raw.account.key ∧ allowed b) := by
  have parts : check q = (capacityKey q >>= fun _ => inspect q) := by
    simp only [check,CohortCloseAccounts.capacity,AdlPermitAccounts.derive,capacityKey,
      MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (capacityAddress (q:=q) im.capacity.key room) fun _ _ fr =>
    asSpec (fields (im.later fr) hd)

end Program.CohortCloseCapacity
