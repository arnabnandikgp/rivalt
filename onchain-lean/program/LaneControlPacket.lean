import LaneControlTable

namespace Program.LaneControlPacket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneControlRoute
open MakerDynamic (data name)
open GovernInput GovernCheck
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open BankOriginal (Unique)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : LaneControlRule.Env} {keys : Nat → Key}

open CpiInvokeAuto LaneControlTable
open LaneControlWire (payload)
variable {seeds q b : Ptr} {msg : Bytes}

def roles (p : Ptr) (xs : List SerializedAccSpec) : Views :=
  ⟨producer p xs,owner p xs,ctrl p xs,book p xs⟩

structure Packet (s u : SvmState) (a : Views) (seeds b : Ptr) (msg : Bytes) : Prop where
  data : BytesAt u (s.stackSp-488) (payload msg)
  size : b.toNat+744 = s.stackSp.toNat
  record : ∃ t, Frame s t 488 ∧ t.stackSp = s.stackSp-488 ∧
    CpiInvokeSpec t u (layout a b (seeds+96)).call a.producer ⟨s.stackSp-488,485⟩ (entries a) (views a)
  frame : Frame s u 744

theorem marshal (a : Views) (g q : Ptr) (size : b.toNat+256 = t.stackSp.toNat)
    (high : t.stackSp.toNat ≤ STACK_MEM_HI.toNat) (live : ∀ v ∈ views a, AccWindow v) :
    ∃ u, tables a b g q {t with stackSp := b} = .ok () u ∧
      CpiInvokeSpec t u (layout a b g).call a.producer ⟨q,485⟩ (entries a) (views a) ∧
      Frame t u 256 := by
  have init : CpiScratchFrame b t.stackSp t {t with stackSp := b} :=
    ⟨rfl,rfl,rfl,rfl,rfl,rfl,rfl,rfl,fun _ _ => rfl,rfl⟩
  obtain ⟨u,op,valid,done⟩ := marshalLayout_ok .metasFirst (layout a b g) a.producer
    ⟨q,485⟩ (fit a g (by omega) high) init (Nat.le_refl _) live
  change tables a b g q {t with stackSp := b} = .ok () u at op
  have quiet : traceOf u = traceOf t := silent a b g q {t with stackSp := b} u op
  exact ⟨u,op,valid,by rw [done.sp,size],done.agreeAbove,quiet⟩

theorem prepare (seeds : Ptr) (input : BytesAt s (ix p xs) msg) (wide : 493 ≤ msg.length)
    (after : s.stackSp.toNat ≤ (ix p xs).toNat) (room : 744 < s.stackSp.toNat)
    (high : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (live : ∀ v ∈ views (roles p xs), AccWindow v) :
    ∃ b u, send p xs seeds s = invoke b (seeds+96) u ∧ Packet s u (roles p xs) seeds b msg := by
  let dst := s.stackSp-488
  have top : dst.toNat+488 = s.stackSp.toNat := by
    unfold dst
    rw [u64_sub_toNat_noWrap (by change 488 ≤ _;omega),show (488:Ptr).toNat = 488 by rfl]
    omega
  obtain ⟨t,copy,data,here,fr⟩ := LaneControlPayload.written input wide after top
  let b := t.stackSp-256
  have size : b.toNat+256 = t.stackSp.toNat := by
    have ht := fr.level
    unfold b
    rw [u64_sub_toNat_noWrap (by rw [here];change 256 ≤ _;omega),show (256:Ptr).toNat = 256 by rfl]
    omega
  obtain ⟨u,tab,valid,done⟩ := marshal (roles p xs) (seeds+96) dst size
    (by rw [here];omega) live
  refine ⟨b,u,?_,OwnerScratch.keepInput data (by rw [here];exact Nat.le_refl _) (below done),?_,
    ⟨t,fr,here,valid⟩,compose fr done⟩
  · have first : stackAlloc 488 s = .ok dst {s with stackSp := dst} := rfl
    have second : stackAlloc 256 t = .ok b {t with stackSp := b} := rfl
    rw [send,MakerClock.bind first,MakerClock.bind copy]
    change LaneControl.invoke (roles p xs).owner (roles p xs).ctrl (roles p xs).book
      (roles p xs).producer seeds dst t = _
    rw [LaneControlTable.split,MakerClock.bind second,MakerClock.bind tab]
  · rw [here] at size
    omega

end Program.LaneControlPacket
