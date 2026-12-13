import React from 'react';

interface IconBtnProps {
  onClick: () => void;
  icon: React.ReactNode;
  label: string;
  className?: string;
  active?: boolean;
  disabled?: boolean;
}

export const IconBtn: React.FC<IconBtnProps> = ({ 
  onClick, 
  icon, 
  label, 
  className = '', 
  active = false,
  disabled = false
}) => {
  return (
    <button
      onClick={onClick}
      title={label}
      aria-label={label}
      disabled={disabled}
      type="button"
      className={`
        h-8 w-8 flex items-center justify-center rounded-[4px]
        transition-all duration-150 border border-transparent
        ${disabled ? 'opacity-30 cursor-not-allowed' : 'cursor-pointer'}
        ${!disabled && active 
          ? 'text-orange-500 bg-[#262626] border-[#333]' 
          : 'text-[#a3a3a3] hover:text-white hover:bg-[#262626] hover:border-[#333]'}
        ${className}
      `}
    >
      {icon}
    </button>
  );
};