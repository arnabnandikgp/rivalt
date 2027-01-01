import BackstopReleaseRoute
import LaneEndCursor

namespace Program.BackstopReleaseOriginal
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

theorem unique (h : Input s p len xs rt rows) : BankOriginal.Unique xs ↔ distinct rows := by
  rw [BankAlias.distinct h.canonical,distinct,List.Nodup,List.pairwise_map,List.pairwise_iff_getElem]
  have sz := h.count
  constructor
  · intro pairs i j hi hj lt
    have notEq := pairs j (by omega) i lt
    simpa only [OrderInput.name,List.getElem?_eq_getElem hi,List.getElem?_eq_getElem hj,
      Option.map_some,Option.getD_some] using notEq
  · intro pairs j hj i lt
    have hi : i < rows.length := by omega
    have hi' : j < rows.length := by omega
    simpa only [OrderInput.name,List.getElem?_eq_getElem hi,List.getElem?_eq_getElem hi',
      Option.map_some,Option.getD_some] using pairs i j hi hi' lt

theorem projected (h : Input s p len xs rt rows) (fresh : BankOriginal.Unique xs) :
    rows.map (·.raw) = BankTable.records s p xs := by
  apply List.ext_getElem
  · rw [List.length_map,BankTable.count,h.count]
  intro i _ high
  rw [BankTable.count] at high
  have key := h.original i high (fresh i high)
  have idx := BankTable.readAt (s:=s) (p:=p) high
  rw [List.getElem?_eq_getElem (by rw [h.count];exact high)] at key
  rw [List.getElem?_eq_getElem (by rw [BankTable.count];exact high)] at idx
  rw [List.getElem_map,Option.some.inj key,Option.some.inj idx]

theorem tail (h : Input s p len xs rt (f.list rest)) (fresh : BankOriginal.Unique xs) :
    rest.map (·.raw) = LaneEndLookup.tail s p xs := by
  rw [LaneEndLookup.tail,←projected h fresh]
  rfl

theorem checked (h : BankObserved.Input s p xs len) (fr : Frame s t used)
    (eq : i+1+count = xs.length) (size : n.toNat = count) :
    BackstopRelease.originals (accPtr p xs i) n t = .ok () u ↔
    (∀ j, i < j → j < xs.length → (descriptor xs j).isDup = false) ∧ u = t := by
  induction count generalizing i n with
  | zero =>
    have z : n = 0 := UInt64.toNat_inj.mp size
    rw [z,BackstopRelease.originals,dite_eq_left rfl]
    change SvmStep.ok () t = SvmStep.ok () u ↔ _
    simp only [SvmStep.ok.injEq,true_and]
    exact ⟨fun e => ⟨fun j _ _ => by omega,e.symm⟩,fun h => h.2.symm⟩
  | succ count ih =>
    obtain ⟨nz,left⟩ := LaneEndCursor.decrease size
    have next : i+1 < xs.length := by omega
    rw [BackstopRelease.originals,dite_eq_right nz,MakerClock.bind (BankWithdrawalCursor.next h fr (by omega))]
    by_cases original : (descriptor xs (i+1)).isDup = false
    · have marker := BankWithdrawalCursor.read h fr next
      rw [BankWithdrawalCursor.marker,original] at marker
      have hit : rawLoadU8 (accPtr p xs (i+1)) t = .ok ABI.nonDupMarker t :=
        congrArg (fun a => SvmStep.ok a t) marker
      rw [MakerClock.bind hit]
      change BackstopRelease.originals (accPtr p xs (i+1)) (n-1) t = .ok () u ↔ _
      rw [ih (by omega) left]
      constructor
      · rintro ⟨ok,rfl⟩
        exact ⟨fun j lt hi => by
          by_cases a : j = i+1
          · rw [a];exact original
          exact ok j (by omega) hi,rfl⟩
      · exact fun h => ⟨fun j _ high => h.1 j (by omega) high,h.2⟩
    · constructor
      · intro op
        simp only [bind_ok_iff,OwnerContext.one,rawLoadU8,SvmStep.ok.injEq,
          require_ok_iff,beq_iff_eq] at op
        obtain ⟨_,_,⟨rfl,rfl⟩,_,⟨_,rfl⟩,_,⟨k,_⟩,_⟩ := op
        exact (original (BankDescriptor.original h next fr k)).elim
      · exact fun h => (original (h.1 (i+1) (by omega) next)).elim

end Program.BackstopReleaseOriginal
