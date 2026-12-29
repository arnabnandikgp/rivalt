import BankFundBank

namespace Program.BankFundRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}
open ObserveFundRoute BankSetupSpace
variable (body : Body xs (receiver s p xs len)) (h : BankFundService.Runtime s p xs len e keys)
    (yes : auth (slots p xs len) s = .ok () t)
open BankFundService
variable (both : Both t v (slots p xs len))
include body h yes both

theorem depth : v.stackSp.toNat + 1184 = s.stackSp.toNat := by
  obtain ⟨u,op,next⟩ := both
  have x := (start body h yes).level
  have y := (first body h yes op).depth
  have z := (second body h yes op next).depth
  omega

theorem clock (frame : Frame v w 112) : ObserveRisk.Clock w e := by
  have down := depth body h yes both
  obtain ⟨u,op,next⟩ := both
  have x : w.unixTimestamp = v.unixTimestamp := congrArg Prod.fst frame.trace
  have y := (second body h yes op next).time
  have z := (first body h yes op).time
  have prior : t.unixTimestamp = s.unixTimestamp := congrArg Prod.fst (start body h yes).trace
  have step := frame.level
  have room := h.room
  have low := h.serialized.low
  have align := h.aligned
  exact ⟨by omega,by omega,by omega,by rw [x,y,z,prior,h.now]⟩

theorem afterCalls (im : BytesAt s q bs) (above : (OwnerPair.message p xs).toNat ≤ q.toNat) :
    BytesAt v q bs := by
  obtain ⟨u,op,next⟩ := both
  have last := BankFundSpace.after h.serialized (i := 7) (by have := body.count;omega)
  apply BankFundMeta.keep im
  intro k lo _
  exact BankFundInspect.tail h.serialized body.count body.parents (start body h yes) body.fund
    (first body h yes op) body.acc (second body h yes op next) (Nat.le_trans last (Nat.le_trans above lo))

theorem rowImage (nz : 0 < i) (lt : i < 6) (field : Field xs i n (receiver s p xs len)) :
    Image v (accPtr p xs i) (row s p xs i) := by
  have tab := (context body h).table
  have cnt := body.count
  have idx : i < xs.length := by omega
  have old := BankTable.image tab (i := i) (n := n)
    ⟨idx,field.width,(context body h).passive _ idx field.owner⟩
  have down : v.stackSp.toNat ≤ s.stackSp.toNat := by have := depth body h yes both;omega
  obtain ⟨u,op,next⟩ := both
  have low := BankRegion.order tab (i := 1) nz (by omega)
  have top := BankRegion.ends tab idx lt (by omega)
  rw [BankRegion.offset tab idx] at top
  have fit := (accPtr p xs 6).toNat_lt
  have same {k : Ptr} (a : (accPtr p xs i).toNat ≤ k.toNat)
      (b : k.toNat < (accPtr p xs 6).toNat) :=
    BankFundInspect.between h.serialized body.count body.parents (start body h yes) body.fund
      (first body h yes op) body.acc (second body h yes op next) (Nat.le_trans low a) b
  have pos : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have fix : BankFundMeta.Fixed s v (accPtr p xs i) :=
    ⟨by omega,down,fun _ l r => same l (by omega),fun _ l r => same (by omega) (by omega)⟩
  refine ⟨BankFundMeta.info fix old.info,Nat.le_trans down old.above,
    BankFundMeta.keep old.bytes ?_,?_,Nat.le_trans down old.flag,old.dataAccount⟩
  · rw [BankTable.size]
    have data := (bound tab idx).data
    intro k l r
    exact same (by omega) (by omega)
  · exact (BankFundMeta.bit fix 2 (by decide)) ▸ old.writable

theorem snapshot :
    ObserveAccess.Risk v (accPtr p xs 2) (accPtr p xs 3) (accPtr p xs 5) (OwnerPair.program p xs len)
      e (row s p xs 2) (row s p xs 3) (row s p xs 5) := by
  have down := depth body h yes both
  have room := h.room
  have low := h.serialized.low
  have wire := h.serialized.wire
  have pid := (BankLayout.instruction wire low).2.2
  rw [h.id] at pid
  have high := wire.noWrap
  have baseEq : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have last : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  have up := pid.above
  exact ⟨rowImage body h yes both (by decide) (by decide) body.risk,
    rowImage body h yes both (by decide) (by decide) body.parents.2.market,
    (rowImage body h yes both (by decide) (by decide) body.parents.1.domain).info.address,
    ⟨by omega,afterCalls body h yes both pid.bytes (by omega)⟩,
    BankTable.size.trans body.risk.width,BankTable.size.trans body.parents.2.market.width,
    by omega,(h.service body).risk _ _ yes both⟩

end Program.BankFundRead
