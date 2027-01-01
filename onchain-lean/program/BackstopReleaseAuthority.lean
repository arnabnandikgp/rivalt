import BackstopReleaseAddress

namespace Program.BackstopReleaseAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}
open BackstopReleaseRoute
open StartInput (Input)
open BankTable (descriptor)
open GovernInput (Frame)
variable {q : Slots} {i count used : Nat}

open BackstopReleaseHeader (Images)
open BackstopReleaseAddress (Responses)
open GovernInput (compose keyAfter)
open GovernCheck (Spec combine before asSpec)

variable (im : Images s q rt f) (head : header rt f)
include im head

theorem capacity (fr : Frame s t used) (u : SvmState) :
    requireKeyEq (dataPtr q.c+42) (keyPtr q.p) 2001 t = .ok () u ↔
    key f.capacity.raw 42 = f.position.raw.account.key ∧ u = t := by
  have a := (MakerHeader.later im.base.capacity fr).bytes
  have one : AccountImage.KeyAt t (dataPtr q.c+42) (key f.capacity.raw 42) :=
    AccountImage.asKey a 42 (Nat.le_trans (by decide) head.1.2.2.2.1.2.1)
  exact (requireKeyEq_ok_iff ..).trans (and_congr_left fun _ =>
    AccountImage.keyEq one (keyAfter im.pos.info.address fr).bytes.data)

theorem position (fr : Frame s t used) (u : SvmState) :
    BackstopRelease.linked q.m q.c q.p t = .ok () u ↔
      linked f.margin.raw f.capacity.raw f.position.raw ∧ u = t := by
  have a := (MakerHeader.later im.pos fr).bytes
  have c := (MakerHeader.later im.base.capacity fr).bytes
  have hc : 127 ≤ f.capacity.raw.data.length := head.1.2.2.2.1.2.1
  have ha := head.2.2.1.2.1
  have ma := keyAfter im.base.margin.info.address fr
  have own : AccountImage.KeyAt t (dataPtr q.p+10) (key f.position.raw 10) :=
    AccountImage.asKey a 10 (by omega)
  have ver : t.mem (dataPtr q.p+8) = byte f.position.raw 8 := AccountImage.asByte a 8 (by omega)
  have live : t.mem (dataPtr q.p+44) = byte f.position.raw 44 := AccountImage.asByte a 44 (by omega)
  have shard : t.readU16 (dataPtr q.p+42) = 0 ↔ read f.position.raw.data 42 2 = 0 := by
    rw [←UInt16.toNat_inj,←OwnerRead.read16 a 42 (by omega)];rfl
  have market : t.readU32 (dataPtr q.p+53) = t.readU32 (dataPtr q.c+74) ↔
      read f.position.raw.data 53 4 = read f.capacity.raw.data 74 4 := by
    rw [← UInt32.toNat_inj,← read32 a 53 (by omega)]
    exact (congrArg (fun n => (t.readU32 (dataPtr q.p+53)).toNat = n)
      (show (t.readU32 (dataPtr q.c+74)).toNat = read f.capacity.raw.data 74 4 from
        read32 c 74 (by change 74 + 4 ≤ f.capacity.raw.data.length;omega))).to_iff
  change Address.Stored t (keyPtr q.m) f.margin.raw.account.key at ma
  simp [BackstopRelease.linked,linked,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq own ma.bytes.data,ver,live,market,shard,and_assoc]

theorem record (fr : Frame s t used) (u : SvmState) :
    BackstopRelease.membership q.m q.c q.p q.r t = .ok () u ↔
      membership f.margin.raw f.capacity.raw f.position.raw f.membership.raw ∧ u = t := by
  have a := (MakerHeader.later im.member fr).bytes
  have c : BytesAt t (dataPtr q.c) f.capacity.raw.data := (MakerHeader.later im.base.capacity fr).bytes
  have m : BytesAt t (dataPtr q.m) f.margin.raw.data := (MakerHeader.later im.base.margin fr).bytes
  have hc : 127 ≤ f.capacity.raw.data.length := head.1.2.2.2.1.2.1
  have hm : 162 ≤ f.margin.raw.data.length := head.1.2.1.2.1
  have ha := head.2.2.2.2.1.2.1
  have own : AccountImage.KeyAt t (dataPtr q.r+10) (key f.membership.raw 10) :=
    AccountImage.asKey a 10 (by omega)
  have dom : readPubkey t (dataPtr q.r+42) = readPubkey t (dataPtr q.m+10) ↔
      key f.membership.raw 42 = key f.margin.raw 10 :=
    AccountImage.keyEq (AccountImage.asKey a 42 (by omega)) (AccountImage.asKey m 10 (by omega))
  have ver : t.mem (dataPtr q.r+8) = byte f.membership.raw 8 := AccountImage.asByte a 8 (by omega)
  have mode : t.mem (dataPtr q.r+74) = byte f.membership.raw 74 := AccountImage.asByte a 74 (by omega)
  have idx : t.mem (dataPtr q.r+81) = byte f.membership.raw 81 := AccountImage.asByte a 81 (by omega)
  have market : t.readU32 (dataPtr q.r+75) = t.readU32 (dataPtr q.c+74) ↔
      read f.membership.raw.data 75 4 = read f.capacity.raw.data 74 4 := by
    rw [← UInt32.toNat_inj,← read32 a 75 (by omega),← read32 c 74 (by omega)]
    rfl
  simp [BackstopRelease.membership,membership,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq own (keyAfter im.pos.info.address fr).bytes.data,
    dom,ver,mode,market,idx,and_assoc]

set_option maxHeartbeats 700000 in
theorem checked (service : Responses s q rt f) (space : 544 ≤ s.stackSp.toNat) :
    Spec s (auth q s) 544 (authentic rt f) := by
  unfold auth BackstopRelease.authorize authentic
  have base := BackstopExitAuthority.checked im.base head.1 service.base (by omega)
  simp only [BackstopExitAuthority.auth,Slots.notice] at base
  refine combine (f:=BackstopExit.authorize q.o q.m q.c q.pid) (a:=224) (b:=320) base ?_
  intro t _ first
  have start := first.level
  refine before (capacity im head first) ?_
  rw [←service.position t first]
  refine combine (f:=BackstopRelease.positionKey q.m q.c q.p q.pid) (a:=120) (b:=200) (BackstopReleaseAddress.position (keyAfter im.pos.info.address first) (by omega)) ?_
  intro u _ second
  have two : Frame s u 344 := compose first second
  have after := two.level
  refine before (position im head two) ?_
  rw [←service.execution u two]
  refine combine (f:=BackstopRelease.recordKey q.p q.r q.pid) (a:=88) (b:=112) (BackstopReleaseAddress.exec (keyAfter im.member.info.address two) (by omega)) ?_
  intro v _ third
  have three : Frame s v 432 := compose two third
  have pre := three.level
  refine before (record im head three) ?_
  rw [←service.budget v three]
  refine combine (f:=BackstopRelease.budgetKey q.c q.b q.pid) (a:=112) (b:=0) (BackstopReleaseAddress.budget (keyAfter im.budget.info.address three) (by omega)) ?_
  intro w _ fourth
  apply asSpec
  intro x
  have wide := head.2.2.2.2.2.1.2.1
  have ver : w.mem (dataPtr q.b+8) = byte f.budget.raw 8 :=
    AccountImage.asByte (MakerHeader.later im.budget (compose three fourth)).bytes 8 (by omega)
  simp [bind_ok_iff,require_ok_iff,ver]
  exact fun _ => eq_comm

end Program.BackstopReleaseAuthority
